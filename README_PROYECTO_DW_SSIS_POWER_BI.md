# Proyecto hospitalario: ETL, modelo estrella y Power BI

## 1. Propósito y alcance

El proyecto organiza datos hospitalarios para análisis y KPI en Power BI:
lleva atenciones de Oracle MV a staging, carga dimensiones y hechos en
`DW_HOSPITAL` y complementa el modelo con detalles de facturación electrónica
FEL. SSIS orquesta las etapas; el modelo estrella permite analizar medidas por
fecha y, en atenciones, por paciente, convenio, servicio y hora.

Esta guía integra las carpetas del proyecto, los procedimientos SQL y la
captura del flujo maestro proporcionada por el usuario. La
[documentación específica de FEL](README_FACT_FEL_DETALLE.md) profundiza en
sus reglas, instalación y sincronización.

**Alcance de la evidencia:** se revisaron los SQL, la captura, los paquetes
guardados del proyecto SSIS indicado en conversaciones anteriores y los
metadatos de los dos modelos abiertos en Power BI Desktop el 07/12/2026.
También se consultó la documentación y conversaciones anteriores. Una sesión
abierta de Power BI puede contener cambios no guardados. Esta revisión no
ejecutó cargas, no comprobó la versión desplegada en SSISDB ni la definición
instalada en SQL Server y no verificó resultados actuales de los KPI.

El [LEEME original](../LEEME.txt) describe una entrega anterior que situaba
el maestro en una fase futura. Después se construyó un maestro y sus archivos
se encuentran en el proyecto Visual Studio, fuera de `DW_HOSPITAL_SQL`.

## 2. Arquitectura general

```text
Oracle MV / DBAMV
   | consulta Oracle directa en el paquete actual
   v
SSIS ETL_01_ATENCIONES
   |   DW_HOSPITAL_STAGING: ctl.ETL_CARGAS
   |-> landing.RAW_ATENCIONES (texto por fila y lote)
   |-> stg.usp_ProcesarAtencionesDesdeRaw
   v
stg.STG_ATENCIONES (tipado, validado, una fila vigente por origen y atención)
   |
   +-> DIM_PACIENTE, DIM_CONVENIO, DIM_SERVICIO
   +-> DIM_FECHA y DIM_HORA
   +-> FACT_ATENCIONES

FEL.dbo.Dte + FEL.dbo.DteDetalle
   | SSIS ETL_03_FACT_FEL / procedimiento FEL
   v
FACT_FEL_DETALLE ---> DIM_FECHA compartida

DW_HOSPITAL ---> vistas pbi ---> Cubo_Seguros_HospitalUpgrade ---> KPI

Oracle MV ---> réplica ORACLE_DBAMV en SQL Server
                     |
                     +-- consulta SQL ---> VentasAtencion_Dinamico ---> KPI
```

La primera rama usa `DW_HOSPITAL_STAGING` para RAW, validación y control.
La carga FEL descrita en los SQL lee directamente la base `FEL`, usa la
dimensión de fecha del DW y registra su ejecución en el mismo control ETL;
no pasa por `STG_ATENCIONES`.
El paquete CSV sigue siendo una alternativa en el proyecto, pero el maestro
guardado llama al paquete de Oracle. `VentasAtencion_Dinamico` usa la réplica
`ORACLE_DBAMV` directamente, no las facts del DW: son dos circuitos de
análisis relacionados por su origen de negocio, no una misma fuente física.

## 3. Flujo maestro SSIS observado

La [captura del flujo maestro](Flujo_Maestro_SSIS.png) muestra la pestaña
`ETL_00_MAEST...dtsx` en el diseñador y estas dependencias visuales:

```text
EJECUTAR_ETL_01_ATENCIONES
    -> EJECUTAR_DIM_PACIENTE
    -> EJECUTAR_DIM_CONVENIO
    -> EJECUTAR_DIM_SERVICIO
    -> EJECUTAR_DIM_FECHA
         +-> EJECUTAR_ETL_03_FACT_FEL
         +-> EJECUTAR_DIM_HORA -> EJECUTAR_ETL_02_FACT_ATENCIONES
```

Se examinó el proyecto
[ETL_VentasHospitalDWCopiaSecured](../../../source/repos/ETL_VentasHospitalDWCopiaSecured/),
identificado por el usuario en el chat previo. Su
[maestro guardado](../../../source/repos/ETL_VentasHospitalDWCopiaSecured/ETL_00_MAESTRO.dtsx)
contiene esas mismas conexiones entre tareas y llama directamente a los cinco
procedimientos de dimensión de `SP_SQL`. Las dos ramas salen de fecha y
pueden avanzar en paralelo según el runtime; no se observa una dependencia de
FEL respecto de `ETL_02`. Antes de refrescar un informe que dependa de ambas
facts hay que comprobar ambas ramas. No se observa una tarea de actualización
Power BI en el maestro.

| Paquete guardado | Tareas y comportamiento observado |
|---|---|
| [ETL_01_ATENCIONES_ORACLE](../../../source/repos/ETL_VentasHospitalDWCopiaSecured/ETL_01_ATENCIONES_ORACLE.dtsx) | Inicia lote `ETL_ATENCIONES_ORACLE`, obtiene `ID_CARGA`; el flujo tiene origen ADO.NET de Oracle, componente de script y destino `landing.RAW_ATENCIONES`. Al terminar el flujo llama `stg.usp_ProcesarAtencionesDesdeRaw`; ante fallo del flujo tiene una tarea para marcar `ERROR`. |
| [ETL_01_ATENCIONES_CSV](../../../source/repos/ETL_VentasHospitalDWCopiaSecured/ETL_01_ATENCIONES_CSV.dtsx) | Alternativa CSV: registra lote, carga landing, marca `RAW_OK` y procesa STG; incluye tareas de error para las etapas indicadas en el paquete. No es el hijo que referencia este maestro guardado. |
| [ETL_02_CARGAR_FACT_ATENCIONES](../../../source/repos/ETL_VentasHospitalDWCopiaSecured/ETL_02_CARGAR_FACT_ATENCIONES.dtsx) | Ejecuta `dbo.usp_CargarFactAtenciones` con resultado de una fila; mapea estado y conteos de insertadas, actualizadas y procesadas a variables SSIS. |
| [ETL_03_CARGAR_FACT_FEL](../../../source/repos/ETL_VentasHospitalDWCopiaSecured/ETL_03_CARGAR_FACT_FEL.dtsx) | Ejecuta `dbo.usp_Cargar_FACT_FEL_DETALLE` sin parámetros ni mapeo de resultados visible. El procedimiento gestiona el control FEL. |

Existe también [otro proyecto local](../../../source/repos/ETL_VentasHospitalDW/).
No asumir que ambas copias, el diseñador con cambios sin guardar y SSISDB sean
idénticos. La inspección anterior en chat señaló un problema de base de
conexión al probar FEL y una interrupción de red al cargar RAW; son hechos
históricos, no una prueba del estado actual. No se han vuelto a comprobar
despliegue, credenciales, permisos efectivos ni ejecuciones.

## 4. Inventario de archivos y función

| Ubicación | Contenido y función |
|---|---|
| [01_STAGING](../01_STAGING/) | [Script de staging](../01_STAGING/DW_HOSPITAL_STAGING_SQLServer2019.sql): esquemas, tablas, índices, procedimiento de validación, vistas y ejemplo de lote. |
| [02_DW](../02_DW/) | [Estructura](../02_DW/01_DW_HOSPITAL_ESTRUCTURA.sql) de cinco dimensiones y `FACT_ATENCIONES`; [carga incremental conjunta](../02_DW/02_DW_HOSPITAL_CARGAR_DIMENSIONES_DESDE_STG.sql) de dimensiones desde staging. |
| [03_OPERACION](../03_OPERACION/) | [Invocación de la fact](../03_OPERACION/01_EJECUTAR_CARGA_FACT_ATENCIONES.sql) y [validación del DW](../03_OPERACION/02_VALIDAR_ESTADO_DW.sql). |
| [SP_SQL](../SP_SQL/) | Consulta Oracle, cinco procedimientos de dimensión, el procedimiento de fact de atenciones y dos actualizaciones de clasificación. |
| [04_DOCUMENTACION](./) | Esta guía, [diseño DBML](Diseno_Modelo_Estrella_Hospital_FEL.dbml), [configuración visual del diagrama](Diseno_Modelo_Estrella_Hospital_FEL.dbdiagram), [SQL FEL copiados](DW_HOSPITAL_DDL/) y [guía FEL](README_FACT_FEL_DETALLE.md). |
| Raíz | Scripts individuales de [paciente](../DIM_PACIENTE.sql), [convenio](../DIM_CONVENIO.sql), [servicio](../DIM_SERVICIO.sql), [fecha](../DIM_FECHA.sql), [hora](../DIM_HORA.sql) y [FACT_ATENCIONES](../FACT_ATENCIONES.sql). Son alternativas individuales de creación/carga o estructura, no necesariamente una secuencia adicional que deba ejecutarse completa. |

El [staging completo de la raíz](../DW_HOSPITAL_STAGING_SQLServer2019%20%281%29.sql)
coincide por hash con el de `01_STAGING`. El
[otro archivo de staging de la raíz](../DW_HOSPITAL_STAGING_SQLServer2019.sql)
es distinto y termina durante la definición de objetos de control; no
sustituye al script completo. No se debe ejecutar cada copia o alternativa a
ciegas: primero comparar con los objetos y definiciones instaladas.

## 5. Extracción y staging de atenciones

### 5.1 Oracle y archivo de entrada

La [consulta Oracle](<../SP_SQL/SELECT S1.CD_ATENDIMENTO, S1.sql>) consulta
tablas y vistas `DBAMV`, incluyendo `ATENDIME`, `PACIENTE`, `CONVENIO`,
`ORI_ATE`, `ITFAT_NOTA_FISCAL`, `NOTA_FISCAL`, `REG_FAT`, `REG_AMB` y
`V_CONSULTA_PARCELA_RECEBER`. Agrupa por datos de atención, paciente,
convenio y servicio; diferencia facturas asociadas a una sola atención y
facturas de remesa con varias atenciones. Entre otras reglas, usa `1.12` en
cálculos de cuenta, separa hospital y ajenos según clasificación, y obtiene
descuento desde `ITFAT_NOTA_FISCAL`.

El filtro activo toma desde el inicio del día actual menos 29 días hasta
antes del día siguiente: **30 días calendario incluyendo hoy**, según la
fecha de Oracle. Existe un filtro por parámetros comentado. Por ello, esa
consulta por sí sola no demuestra una extracción histórica completa ni la
actualización de atenciones anteriores a la ventana. El script de staging
describe como origen inicial un CSV exportado desde Oracle con DBeaver; la
flujo inicial era CSV. En el paquete Oracle guardado, el texto de la consulta
coincide con el archivo local al normalizar espacios: la extracción directa
actual revisada no requiere ese CSV como entrada.

**Conciliación pendiente:** en la segunda rama principal (`remesa`) del
`UNION ALL`, el primer importe después de los atributos tiene alias
`VL_FACTURA`, pero en la primera rama esa posición corresponde a
`VL_CUENTA_FAT`. `UNION ALL` alinea por posición, no por alias:

| Columna resultante según la primera rama | Expresión situada en esa posición en remesas |
|---|---|
| `VL_CUENTA_FAT` | Subconsulta identificada como `VL_FACTURA`. |
| `VL_HOSPITAL` | `SUM(S.VL_CUENTA_FAT)`. |
| `VL_FACTURA` | `SUM(S.VL_HOSPITAL)`. |

Esto describe la correspondencia del código, no prueba qué resultado deseaba
Finanzas ni cuantifica su impacto. Validar con ejemplos de facturas de una
atención y de remesa, a la misma fecha de corte, comparando por separado
cuenta, hospital, factura, ajenos, cobrado y saldo en Oracle, RAW/STG, fact
y Power BI. Revisar duplicación por joins y nulos en los casos elegidos.
Además acordar cómo actualizar correcciones en atenciones de más de 30 días,
pues la extracción recurrente no las vuelve a consultar. No se modificó el
SQL ni se ejecutó esa conciliación en esta revisión.

### 5.2 RAW, control y STG

El script completo de staging usa `DW_HOSPITAL_STAGING`:

| Objeto | Papel |
|---|---|
| `ctl.ETL_CARGAS` | Una entrada por carga: proceso, origen, archivo, estado, fechas y conteos. |
| `landing.RAW_ATENCIONES` | Una fila física por lote y `NUMERO_FILA`; conserva campos de negocio como texto. |
| `stg.STG_ATENCIONES` | Datos tipados y vigentes, con clave única `SISTEMA_ORIGEN + CD_ATENDIMENTO`. |
| `ctl.ETL_ERRORES` | Detalle de errores por fila/columna o duplicados. |
| `ctl.ETL_LOG_DETALLE` | Eventos asociados al proceso. |
| `ctl.vw_ResumenCargas`, `ctl.vw_AtencionesConErrores` | Vistas para inspeccionar cargas y errores de atenciones. |

El ejemplo del script muestra iniciar un lote en control, insertar filas
del CSV en RAW con `ID_CARGA` y `NUMERO_FILA`, y ejecutar
`stg.usp_ProcesarAtencionesDesdeRaw @ID_CARGA`. El procedimiento:

1. Comprueba el lote, marca `VALIDANDO`, limpia errores previos de esa
   entidad y lote para reintento y convierte datos con `TRY_CONVERT`.
2. Valida atención, fecha/hora de atención, convenio, servicio e importes;
   acepta alta vacía, pero rechaza fecha u hora de alta informada inválida.
   Sustituye coma por punto al convertir importes. Una fila puede generar
   varios errores, y las filas con errores no pasan a STG.
3. Entre filas válidas duplicadas por atención en el lote conserva la de
   mayor `NUMERO_FILA` y registra el resto como `DUPLICADO_LOTE`.
4. Calcula un hash SHA-256, actualiza filas existentes solo si cambia el
   hash e inserta claves nuevas. No elimina de STG atenciones ausentes del
   lote. Los importes, salvo el saldo, tienen restricciones no negativas.
5. Calcula duración con la diferencia en segundos entre `HR_ATENDIMENTO` y
   `HR_ALTA2`, dividida entre 3600, o NULL si no hay alta. Marca saldo
   negativo; discrepancia cuando
   `ABS(VL_CUENTA_FAT - (VL_HOSPITAL + VL_AJENOS)) > 0.01`; y duración
   atípica si es negativa o mayor de 720 horas.
6. En la transacción de actualización/inserción registra conteos y estado
   `STG_OK` y un evento; en su bloque de error revierte y registra `ERROR`.
   Las conversiones y la validación inicial ocurren antes de ese bloque:
   no se debe asumir que cualquier fallo anterior quede registrado igual.

`STG_OK` puede coexistir con filas rechazadas: revisar `FILAS_RECHAZADAS` y
los errores antes de dar por completo un lote. `FILAS_VALIDAS` corresponde a
filas válidas no duplicadas del lote, no necesariamente a filas insertadas.

## 6. Modelo estrella de DW_HOSPITAL

El [script de estructura](../02_DW/01_DW_HOSPITAL_ESTRUCTURA.sql) crea
objetos ausentes, índices únicos y seis FK de atenciones; no reconstruye una
tabla ya existente. Sus definiciones fueron reconstruidas para la entrega
descrita en el LEEME y deben contrastarse con el entorno real.

| Tabla | Grano / papel | Atributos o relación |
|---|---|---|
| `FACT_ATENCIONES` | Una atención por `SISTEMA_ORIGEN + CD_ATENDIMENTO`; `SK_ATENCION` es la PK. | FK a paciente, convenio, servicio, hora y fecha de atención; fecha de alta es una segunda FK a fecha y puede ser NULL. |
| `DIM_PACIENTE` | Un código de paciente; SK identity. | Nombre y estado activo. Contiene datos personales: restringir su acceso. |
| `DIM_CONVENIO` | Un código de convenio; SK identity. | Nombre, tipo, particular/seguro, país y activo. |
| `DIM_SERVICIO` | Un código de origen de atención; SK identity. | Descripción, tipo, sede, internamiento, categoría y activo. |
| `DIM_FECHA` | Una fila por fecha; `SK_FECHA` en formato numérico `AAAAMMDD`. | Año, mes, trimestre, semana ISO, día, fin de semana y feriado. |
| `DIM_HORA` | Una fila por hora de 0 a 23. | Franja, marca de hora pico y, en la estructura consolidada, orden de franja. |
| `FACT_FEL_DETALLE` | Una línea FEL por `ID_DETALLE`. | Solo FK a `DIM_FECHA`; no tiene FK a las demás dimensiones ni a la fact de atenciones. |

Las medidas de atención incluyen `DURACION_HORAS`, `VL_CUENTA_FAT`,
`VL_HOSPITAL`, `VL_AJENOS`, `VL_DESCONTO`, `VL_FACTURA`, `VL_DUPLICATA`,
`VL_RECEBIDO` y `VL_SALDO`, además de los tres flags y la trazabilidad de
carga. La definición de carga agregada por el usuario se describe en la
sección 8; corresponde comprobarla contra la versión instalada.

La [definición del modelo DBML](Diseno_Modelo_Estrella_Hospital_FEL.dbml)
representa ambas facts y sus relaciones; úsese como diseño, no como
inventario físico definitivo. Por ejemplo, denomina
`ES_FIN_DE_SEMANA` a un campo llamado `ES_FIN_SEMANA` en los scripts.

## 7. Procedimientos y alternativas de dimensiones

Los cinco archivos de procedimientos de dimensión usan `CREATE OR ALTER`:
ejecutarlos instala o reemplaza definiciones, **no ejecuta la carga**. El
maestro guardado ejecuta los cinco nombres correspondientes.

| Archivo | Comportamiento de la definición local |
|---|---|
| [usp_CargarDimPaciente](../SP_SQL/dbo.usp_CargarDimPaciente.SQL) | Desde `ORACLE_MV`, inserta códigos ausentes con nombre no vacío; para varios nombres usa `MAX` del nombre recortado. No actualiza pacientes existentes. |
| [usp_CargarDimConvenio](../SP_SQL/dbo.usp_CargarDimConvenio.SQL) | Rechaza nombres distintos por código tras recortar extremos; actualiza e inserta preservando SK. Código 3 es particular, los demás seguro; BUPA/PAN-AMERICAN se clasifican internacionales. |
| [usp_CargarDimServicio](../SP_SQL/dbo.usp_CargarDimServicio.SQL) | Rechaza descripciones distintas por código y coincidencias con varias sedes; clasifica tipo, sede, internamiento y categoría; actualiza e inserta conservando SK. Hospital de día no requiere internamiento; bodega y Torre II se clasifican como apoyo. |
| [usp_CargarDimFecha](../SP_SQL/dbo.usp_CargarDimFecha.SQL) | Inserta fechas faltantes del año actual y siguiente con feriado 0. El archivo define el mismo procedimiento dos veces; al ejecutarlo completo queda la segunda definición, que determina el día semanal con `DATEDIFF`. |
| [usp_CargarDimHora](../SP_SQL/dbo.usp_CargarDimHora.SQL) | Inserta horas faltantes 0–23 con cuatro franjas y `ES_HORA_PICO = 0`. |
| [updateConvenio](../SP_SQL/updateConvenio.sql) | Actualiza la clasificación y activa **todas** las filas de convenio en una transacción. No es solo lectura. |
| [updateServicio](../SP_SQL/updateServicio.sql) | Actualiza tipo, sede, internamiento, categoría y activo de **todas** las filas de servicio. Sus reglas no son idénticas a las del procedimiento de servicio. |
| [Consulta Oracle](<../SP_SQL/SELECT S1.CD_ATENDIMENTO, S1.sql>) | Consulta de extracción descrita en la sección 5; es SQL Oracle, no un procedimiento de SQL Server. |

Otras opciones tienen diferencias relevantes:

- La [carga conjunta de 02_DW](../02_DW/02_DW_HOSPITAL_CARGAR_DIMENSIONES_DESDE_STG.sql)
  solo inserta dimensiones faltantes y no actualiza existentes. Selecciona
  el paciente de actualización más reciente, no el `MAX` del procedimiento
  individual; usa reglas propias para convenio y servicio. Genera fecha
  entre el mínimo y máximo de `DT_ATENDIMENTO` en STG y marca horas pico
  7–11 y 14–18. El procedimiento individual de hora pone pico en 0.
- Los scripts individuales de raíz crean dimensiones si faltan y cargan o
  verifican datos. Por ejemplo, convenio y servicio insertan clasificaciones
  pendientes; el de fecha cubre 2026 y el de hora asigna pico 0. El script de
  [fact de raíz](../FACT_ATENCIONES.sql) solo define la tabla si no existe.
- El [ajuste FEL de convenio](DW_HOSPITAL_DDL/05_Ajustar_Procedimiento_Cargar_DIM_CONVENIO.sql)
  redefine el mismo `usp_CargarDimConvenio`, pero también normaliza espacios
  repetidos antes de comprobar conflictos. La última definición instalada
  prevalece; confirmar cuál usa el entorno antes de reemplazarla.
- La [ampliación FEL de fecha](DW_HOSPITAL_DDL/03_Ampliar_DIM_FECHA_2018_2027.sql)
  agrega fechas faltantes de 2018 a 2027, sin actualizar las existentes.

Estas alternativas no son equivalentes ni se deben encadenar automáticamente.
Cuando una rutina solo inserta faltantes, no corrige valores previamente
cargados por otra. Acordar la regla vigente y revisar la definición instalada.

## 8. Carga de hechos y operación

**Atenciones:** [03_OPERACION/01](../03_OPERACION/01_EJECUTAR_CARGA_FACT_ATENCIONES.sql)
comprueba que exista `dbo.usp_CargarFactAtenciones` en `DW_HOSPITAL` y lo
ejecuta; no lo define. La definición aportada está en
[usp_CargarFactAtenciones](../SP_SQL/%E2%80%8Bdbo.usp_CargarFactAtenciones.sql).
El nombre físico comienza con un carácter invisible; tenerlo en cuenta al
buscarlo. El archivo usa `CREATE PROCEDURE`, no `CREATE OR ALTER`: ejecutarlo
si ya existe el procedimiento puede fallar. Antes de instalar cualquier
versión, comparar con la instancia y contar con respaldo.

La definición local filtra `ORACLE_MV` y actualiza las atenciones existentes
por sistema y código, después inserta las nuevas, dentro de una transacción.
Copia medidas, flags y `ID_CARGA_ULTIMA` de STG; no recalcula duración ni
importes y no elimina hechos ausentes de STG. Actualiza todas las filas que
coinciden, aunque no hayan cambiado; `FILAS_ACTUALIZADAS` no mide solo
cambios. En el UPDATE no cambia `FECHA_CARGA`; en inserciones opera el
default de la tabla. Devuelve estado y conteos al paquete `ETL_02`.

El procedimiento usa `INNER JOIN` a paciente por código, fecha de atención
por fecha, convenio por código, servicio por código y hora por hora de
atención. Si falta cualquiera de estas dimensiones —incluido un paciente
NULL o ausente— la atención queda fuera tanto del UPDATE como del INSERT,
sin que el propio procedimiento emita un rechazo específico. El alta usa
`LEFT JOIN`: puede quedar `SK_FECHA_ALTA` en NULL tanto si no hay alta
como si la fecha informada no existe en la dimensión. Conciliar STG contra
fact y revisar ambas situaciones antes de concluir que la carga está completa.

**FEL:** el [script de creación](DW_HOSPITAL_DDL/01_Crear_Procedimiento_FACT_FEL_DETALLE.sql)
define un procedimiento que se ejecuta por separado para crear la tabla.
El [script de carga](DW_HOSPITAL_DDL/02_Crear_Procedimiento_Cargar_FACT_FEL_DETALLE.sql)
define otro que sincroniza el histórico de `Dte` y `DteDetalle`; requiere
fecha, control ETL y aislamiento snapshot en FEL y DW. Actualiza e inserta
filas y **elimina** de la fact las que ya no están en la fuente filtrada.
Una fuente parcialmente incompleta puede causar eliminaciones. La
[guía FEL](README_FACT_FEL_DETALLE.md) documenta filtros, signos, auditoría,
orden y precauciones. El paquete guardado `ETL_03` invoca ese nombre; aún
debe compararse la versión realmente instalada y desplegada.

**Validación:** [03_OPERACION/02](../03_OPERACION/02_VALIDAR_ESTADO_DW.sql)
cuenta las cinco dimensiones y `FACT_ATENCIONES` y muestra si sus FK están
deshabilitadas o no verificadas. No incluye `FACT_FEL_DETALLE`, ni valida
conteos contra los orígenes, resultados SSIS o KPI de Power BI.

## 9. Power BI y uso para KPI

### 9.1 Cubo de seguros hospitalario

El [Cubo_Seguros_HospitalUpgrade.pbix](../../Cubo/Cubo_Seguros_HospitalUpgrade.pbix)
está abierto en Desktop. El modelo observado importa
`pbi.vw_FACT_ATENCIONES` y las cinco vistas `pbi.vw_DIM_*` desde
`DW_HOSPITAL`. Sus seis relaciones de negocio son de muchos a uno y filtro
unidireccional: atención, paciente, convenio, servicio y hora están activas;
fecha de alta está inactiva. Hay también tablas de fecha automáticas.
**No aparece `FACT_FEL_DETALLE` en este modelo abierto.**

En Power Query se calculan por fila `VL_HOSPITAL_NETO` redondeando
`VL_HOSPITAL / 1.12` a dos decimales e `IVA_HOSPITAL` como diferencia
redondeada. La tabla `_Medidas` contiene 80 medidas. Algunos ejemplos
revisados en el modelo abierto:

| Medida | Definición observada |
|---|---|
| `Total Atenciones` | `DISTINCTCOUNT(FACT_ATENCIONES[CD_ATENDIMENTO])`. |
| `Facturacion Total` | `SUM(FACT_ATENCIONES[VL_CUENTA_FAT])`. |
| `Total Cobrado` | `SUM(FACT_ATENCIONES[VL_RECEBIDO])`. |
| `Saldo Pendiente Limpio` | Suma de `VL_SALDO` con filtro de valores mayores que cero. |
| `Facturacion Total Neta` | `[Facturacion Total] - [IVA Hospital]`. |
| `Cobrado por Fecha Alta` | Suma `VL_RECEBIDO` con `USERELATIONSHIP` sobre fecha de alta. |

El PBIX guardado contiene siete páginas: Resumen Ejecutivo, Gerencia
Financiera, Seguros y Convenios, Operaciones, Cartera y Saldos, Calidad de
Datos y Aseguradoras y Laboratorios. La
[documentación previa del cubo](../../Cubo/Documentacion_Proceso_Cubo_Hospitalario.md)
registra su migración, conciliaciones y decisiones históricas; los conteos de
ese documento son una fotografía del 18/11/2026, no resultados actuales.

### 9.2 Ventas por atención dinámico

El [PBIX de ventas](<../../Estadisticas por ventas de atencion/VentasAtencion_Dinamico.pbix>)
y el [proyecto PBIP](<../../Estadisticas por ventas de atencion/VentasAtencion_Dinamico.pbip>)
están fuera de este repositorio. El modelo abierto importa
`Estadisticas_atenciones` mediante una consulta SQL sobre la base
`ORACLE_DBAMV`, no desde `DW_HOSPITAL` ni `FACT_FEL_DETALLE`. La consulta
contiene facturas y notas de crédito/débito desde 01/01/2026 hasta el día
actual, excluye ciertos estados/series y filtra al final atenciones nulas o
cero. La [consulta guardada](<../../Estadisticas por ventas de atencion/VentasAtencion_Dinamico.sql>)
documenta esas reglas. No asumir el mismo grano, filtros, fuente o totales
que el cubo o la fact FEL.

La tabla calculada `DimFecha` cubre años completos según el mínimo y máximo
de emisión importados y se relaciona activamente con `FECHA_EMISION`.
`Medidas` contiene 12 medidas, entre ellas:

| Medida | Definición observada |
|---|---|
| `Facturado bruto` / `Facturación neta` | Sumas de `MONTO_FACTURADO` / `MONTO_NETO`. |
| `Notas netas` | Suma de `MONTO_NOTA_NETO`. |
| `Total neto del periodo` | Suma de `TOTAL_MONTO_NETO`, calculado por la consulta como neto de factura más neto de nota. |
| `Cantidad de atenciones` | `DISTINCTCOUNT` de `CD_ATENDIMENTO`. |
| `Porcentaje facturado dentro del mes` | División de facturación de atenciones dentro del mes entre `Facturación neta`. |

El proyecto guardado muestra las páginas Resumen ejecutivo y Detalle y
análisis; incluye comparaciones por mes y rankings. Revisar signos y
tratamiento de notas en la fuente antes de comparar importes con otros KPI.
Ambos modelos están en modo importación: requieren actualización para leer
cambios de origen. La revisión de metadatos no demuestra una actualización
reciente ni que la conexión o seguridad publicadas sean las mismas.

### 9.3 Interpretación y controles

Además de las medidas observadas, existen estas posibilidades de análisis;
no son automáticamente KPI oficiales ni cifras certificadas:

| Análisis posible | Datos disponibles | Precaución |
|---|---|---|
| Número de atenciones | Conteo de filas de `FACT_ATENCIONES` por fecha, servicio, convenio u hora. | Confirmar alcance de carga y unicidad; una atención no equivale a una línea FEL. |
| Importes de atención | Sumas de cuenta, hospital, ajenos, factura, recibido o saldo. | Conciliar los campos y la extracción de remesas antes de definir indicadores financieros. |
| Duración | Promedio o distribución de `DURACION_HORAS`. | Separar NULL y revisar `FLAG_OUTLIER_TIEMPO`; definir si deben excluirse. |
| Calidad | Conteos de `FLAG_SALDO_NEGATIVO`, `FLAG_DISCREPANCIA` y `FLAG_OUTLIER_TIEMPO`. | Son señales de revisión, no necesariamente errores de negocio. |
| Detalle FEL | Conteo de líneas e importes por fecha, tipo de factura y moneda. | Agrupar por `ID_MONEDA`; la carga no convierte divisas. |

En el diseño SQL la dimensión de fecha puede relacionarse con ambas facts,
pero convenio, paciente, servicio y hora no filtran FEL mediante las FK del
diseño. En los dos modelos abiertos no se observó FEL como tabla de hechos.
No sumar o unir las dos facts como si fueran
el mismo grano: puede haber duplicación o doble contabilización; cualquier
conciliación entre ellas necesita una regla de negocio validada.

Definir con los responsables nombre de cada KPI, fórmula, fuente, grano,
filtros, moneda, manejo de NULL, fecha de corte y responsable de validación.
Proteger nombres de pacientes, clientes y NIT de acuerdo con permisos y
políticas del hospital.

## 10. Secuencia de preparación y control

1. En un ambiente de prueba, respaldar y verificar las bases, permisos,
   conexiones, formato de entrada y definiciones ya instaladas. No suponer que
   scripts `IF NOT EXISTS` actualicen tablas existentes.
2. Revisar la consulta Oracle, en particular ventana, importes de remesa y
   formato de origen. Preparar control y staging con el script completo si
   corresponde; ejecutar ETL_01 según el paquete real y revisar lote, errores
   y conteos.
3. Revisar y acordar las versiones de las cinco cargas de dimensión; asegurar
   cobertura de fechas tanto para atenciones y altas como para FEL. Los
   scripts de fechas ponen feriado 0 para fechas nuevas, no un calendario
   oficial.
4. Confirmar existencia y definición de la carga de `FACT_ATENCIONES`.
   Preparar FEL siguiendo su guía y respetar las dependencias y las dos
   ramas observadas en SSIS.
5. Verificar el fin exitoso de **ambas** ramas antes de publicar o refrescar
   resultados que las requieran. Conciliar muestras y agregados con los
   orígenes; revisar rechazos y los cambios o eliminaciones FEL.
6. Revisar la semántica y seguridad del modelo Power BI, validar KPI con
   negocio y solo entonces distribuir resultados.

Consultas iniciales de lectura, sujetas a permisos y existencia de objetos:

```sql
-- Lotes y errores, sin exponer nombres de pacientes.
SELECT TOP (20) ID_CARGA, COD_PROCESO, ESTADO, FECHA_INICIO, FECHA_FIN,
       FILAS_RAW, FILAS_VALIDAS, FILAS_INSERTADAS, FILAS_ACTUALIZADAS,
       FILAS_RECHAZADAS, MENSAJE
FROM DW_HOSPITAL_STAGING.ctl.ETL_CARGAS
ORDER BY ID_CARGA DESC;

SELECT ID_CARGA, COD_ERROR, COLUMNA, COUNT_BIG(*) AS ERRORES
FROM DW_HOSPITAL_STAGING.ctl.ETL_ERRORES
GROUP BY ID_CARGA, COD_ERROR, COLUMNA
ORDER BY ID_CARGA DESC;

-- Indicadores de calidad de STG; no equivalen a KPI aprobados.
SELECT COUNT_BIG(*) AS ATENCIONES,
       SUM(CONVERT(bigint, FLAG_SALDO_NEGATIVO)) AS SALDOS_NEGATIVOS,
       SUM(CONVERT(bigint, FLAG_DISCREPANCIA)) AS DISCREPANCIAS,
       SUM(CONVERT(bigint, FLAG_OUTLIER_TIEMPO)) AS TIEMPOS_ATIPICOS
FROM DW_HOSPITAL_STAGING.stg.STG_ATENCIONES;

-- Cobertura y distribución de dimensiones de tiempo.
SELECT MIN(FECHA) AS PRIMERA_FECHA, MAX(FECHA) AS ULTIMA_FECHA,
       COUNT_BIG(*) AS FECHAS
FROM DW_HOSPITAL.dbo.DIM_FECHA;
SELECT COUNT_BIG(*) AS HORAS, MIN(HORA_NUM) AS MIN_HORA,
       MAX(HORA_NUM) AS MAX_HORA
FROM DW_HOSPITAL.dbo.DIM_HORA;

-- Atenciones de STG sin correspondencia; una fila puede contarse
-- en más de una columna. Sin fact también puede haber otras causas.
SELECT COUNT_BIG(*) AS TOTAL_STG,
       COUNT_BIG(CASE WHEN P.SK_PACIENTE IS NULL THEN 1 END) AS SIN_PACIENTE,
       COUNT_BIG(CASE WHEN FE.SK_FECHA IS NULL THEN 1 END) AS SIN_FECHA_ATENCION,
       COUNT_BIG(CASE WHEN C.SK_CONVENIO IS NULL THEN 1 END) AS SIN_CONVENIO,
       COUNT_BIG(CASE WHEN V.SK_SERVICIO IS NULL THEN 1 END) AS SIN_SERVICIO,
       COUNT_BIG(CASE WHEN H.SK_HORA IS NULL THEN 1 END) AS SIN_HORA,
       COUNT_BIG(CASE WHEN S.DT_ALTA IS NOT NULL AND FA.SK_FECHA IS NULL
                      THEN 1 END) AS ALTA_INFORMADA_SIN_FECHA,
       COUNT_BIG(CASE WHEN F.SK_ATENCION IS NULL THEN 1 END) AS SIN_FACT
FROM DW_HOSPITAL_STAGING.stg.STG_ATENCIONES AS S
LEFT JOIN DW_HOSPITAL.dbo.DIM_PACIENTE AS P ON P.CD_PACIENTE = S.CD_PACIENTE
LEFT JOIN DW_HOSPITAL.dbo.DIM_FECHA AS FE ON FE.FECHA = S.DT_ATENDIMENTO
LEFT JOIN DW_HOSPITAL.dbo.DIM_FECHA AS FA ON FA.FECHA = S.DT_ALTA
LEFT JOIN DW_HOSPITAL.dbo.DIM_CONVENIO AS C ON C.CD_CONVENIO = S.CD_CONVENIO
LEFT JOIN DW_HOSPITAL.dbo.DIM_SERVICIO AS V ON V.CD_ORI_ATE = S.CD_ORI_ATE
LEFT JOIN DW_HOSPITAL.dbo.DIM_HORA AS H ON H.HORA_NUM = DATEPART(HOUR, S.HR_ATENDIMENTO)
LEFT JOIN DW_HOSPITAL.dbo.FACT_ATENCIONES AS F
       ON F.SISTEMA_ORIGEN = S.SISTEMA_ORIGEN AND F.CD_ATENDIMENTO = S.CD_ATENDIMENTO
WHERE S.SISTEMA_ORIGEN = 'ORACLE_MV';
```

El mínimo, máximo y conteo de fechas no prueban por sí solos que no haya
huecos. Contrastar todas las fechas requeridas con la dimensión. La última
consulta supone claves únicas de dimensión y muestra ausencia de fact, no
detecta hechos existentes que no se actualizaron por falta de dimensión.
Los
controles de FEL están en su guía; no mostrar detalles sensibles en reportes
de diagnóstico sin autorización.

## 11. Evidencia recuperada y validaciones pendientes

Ya se localizaron los paquetes guardados, el SQL de la fact y los dos informes.
Lo pendiente no es volver a buscarlos, sino contrastar:

1. **Despliegue y ejecución:** comparar los archivos guardados con los
   paquetes publicados en SSISDB, la configuración efectiva de conexiones,
   permisos y el historial de ambas ramas. La captura y el XML no demuestran
   que la última ejecución haya concluido correctamente. Un error histórico
   de red al insertar en RAW no demuestra que exista hoy.
2. **Procedimientos instalados:** comparar el SQL local de atenciones, FEL
   y dimensiones con las definiciones de la instancia. Las versiones locales
   de dimensión no necesariamente son las mismas que las publicadas.
3. **Consulta y alcance:** la revisión de remesas del apartado 5.1 es una
   comparación concreta de posiciones de columnas, no una afirmación de
   que todos los KPI estén mal. Seleccionar casos representativos con
   Finanzas, conciliar los importes entre etapas y acordar la ventana de
   actualización de registros antiguos. La documentación anterior registra
   que Finanzas aceptó diferencias históricas de un cierre; eso no demuestra
   que se haya validado esta correspondencia específica.
4. **Completitud de la fact:** revisar atenciones de STG sin dimensiones,
   sin fact y altas sin correspondencia de fecha, además de rechazos. La
   carga puede terminar sin error y omitir filas por los `INNER JOIN`.
5. **Power BI:** comparar lo abierto con lo guardado/publicado, fecha de
   actualización, acceso y filtros; revisar resultados y fórmulas completas
   con negocio. El informe de ventas depende también de que la réplica
   `ORACLE_DBAMV` esté actualizada, independientemente de las dos facts.
6. **Reglas operativas:** validar feriados futuros, horas pico y precisión de
   duración. La documentación histórica señala redondeo de duración a dos
   decimales y posibles efectos en umbrales.
