# Proyecto hospitalario: ETL, modelo estrella y Power BI

## 1. Propósito y alcance

El proyecto organiza datos hospitalarios para análisis y KPI en Power BI:
lleva atenciones de Oracle MV a staging, carga dimensiones y hechos en
`DW_HOSPITAL` y complementa el modelo con detalles de facturación electrónica
FEL. SSIS orquesta las etapas; el modelo estrella permite analizar medidas por
fecha y, en atenciones, por paciente, convenio, servicio y hora.

Esta guía integra las carpetas del proyecto, los procedimientos SQL y la
captura del flujo maestro disponible entre los archivos de documentación. La
[documentación específica de FEL](README_FACT_FEL_DETALLE.md) profundiza en
sus reglas, instalación y sincronización.

**Alcance de la evidencia:** el 07/12/2026 se consultaron en modo de solo
lectura los historiales de SQL Server Agent y SSISDB con autenticación de
Windows. El maestro desplegado y la carga separada de la réplica Oracle
registraron ejecuciones exitosas ese día; el historial también contiene
fallos anteriores del maestro. No se iniciaron cargas manualmente. Sigue
pendiente comparar los paquetes guardados con el artefacto/configuración
desplegados, cotejar definiciones SQL instaladas y revisar la actualización
publicada y los valores actuales de Power BI.

El [LEEME original](../DW_HOSPITAL_SQL/LEEME.txt) describe una entrega anterior que situaba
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
   | procedimiento de carga FEL instalado
   | no se encontró ejecución del paquete FEL en SSISDB
   v
FACT_FEL_DETALLE ---> DIM_FECHA compartida

DW_HOSPITAL ---> vistas pbi ---> Cubo_Seguros_HospitalUpgrade ---> KPI

Oracle MV ---> réplica ORACLE_DBAMV en SQL Server
                     |
                     +-- consulta SQL ---> VentasAtencion_Dinamico ---> KPI
```

La primera rama usa `DW_HOSPITAL_STAGING` para RAW, validación y control.
El procedimiento FEL descrito en los SQL lee directamente la base `FEL`, usa
la dimensión de fecha del DW y registra su ejecución en el mismo control ETL;
no pasa por `STG_ATENCIONES`. El paquete `ETL_03` está en los archivos locales,
pero no apareció en la ejecución del maestro desplegado ni en el historial
FEL de SSISDB consultado el 07/12/2026.
El paquete CSV sigue siendo una alternativa en el proyecto, pero el maestro
guardado llama al paquete de Oracle. `VentasAtencion_Dinamico` usa la réplica
`ORACLE_DBAMV` directamente, no las facts del DW: son dos circuitos de
análisis relacionados por su origen de negocio, no una misma fuente física.

## 3. Flujo SSIS: ejecución y paquetes guardados

### 3.1 Maestro desplegado y ejecuciones observadas

El historial de SQL Server Agent y SSISDB se consultó en modo de solo lectura
el 07/12/2026. El job `JOB_ETL_VENTAS_HOSPITAL` invoca el paquete
`ETL_00_MAESTRO.dtsx`, publicado en la carpeta `Finanzas`, proyecto
`ETL_VentasHospitalDW`.

La última ejecución consultada comenzó el 07/12/2026 a las 12:00 (hora de
Guatemala) y terminó a las 12:00:22 con estado **Correcto** en SSISDB. Sus 14
registros de estadísticas de ejecutables tuvieron resultado exitoso. El
historial del 01/12 al 07/12 muestra 21 ejecuciones: 9 exitosas y 12 fallidas;
la última falla fue el 04/12 a las 12:00. Por tanto, la ejecución más reciente
terminó bien, pero el historial de ese período no fue completamente exitoso.

La ejecución del maestro del 07/12 recorrió esta secuencia:

```text
JOB_ETL_VENTAS_HOSPITAL
  -> ETL_VentasHospitalDW / ETL_00_MAESTRO.dtsx
     -> ETL_01_ATENCIONES_ORACLE
        -> iniciar lote -> extraer Oracle -> RAW -> procesar STG
     -> DIM_PACIENTE -> DIM_CONVENIO -> DIM_SERVICIO
        -> DIM_FECHA -> DIM_HORA
     -> ETL_02_CARGAR_FACT_ATENCIONES -> FACT_ATENCIONES
```

En las estadísticas de esa ejecución no aparece `ETL_03_CARGAR_FACT_FEL` ni
ningún ejecutable FEL. La base muestra instalado `usp_Cargar_FACT_FEL_DETALLE`,
pero en el historial consultado no se encontró ejecución de un paquete FEL en
SSISDB ni un job de SQL Server Agent con pasos FEL. Esto deja la carga FEL sin
estado de ejecución confirmado en ese entorno; no permite afirmar que nunca
se haya ejecutado manualmente o por otra vía.

Hay otro flujo separado para actualizar la réplica Oracle:

| Job / paquete | Última ejecución observada | Historial consultado |
|---|---|---|
| `JOB_ETL_OracleDBAMV` → proyecto `ETL_OracleDBAMV`, paquete `ETL_CARGAR_ORACLE_DBAMV.dtsx` | 07/12/2026 12:12–12:25, **Correcto**. Los 94 ejecutables de esa ejecución registraron resultado exitoso. | 5 ejecuciones entre el 01/12 y el 07/12; las cinco aparecen exitosas. |

Este job actualiza la réplica `ORACLE_DBAMV`; es distinto del maestro que
carga `FACT_ATENCIONES`. Un estado exitoso del job tampoco confirma que el
modelo de Power BI haya terminado su propia actualización.

### 3.2 Paquetes guardados localmente

La captura del diseñador y los archivos locales describen la copia
`ETL_VentasHospitalDWCopiaSecured`. Su maestro guardado muestra estas
conexiones:

```text
ETL_01_ATENCIONES_ORACLE
    -> DIM_PACIENTE -> DIM_CONVENIO -> DIM_SERVICIO -> DIM_FECHA
         +-> ETL_03_FACT_FEL
         +-> DIM_HORA -> ETL_02_FACT_ATENCIONES
```

Esta copia local incluye el paquete FEL; el proyecto que aparece en el
historial de SSISDB se llama `ETL_VentasHospitalDW`. Como los nombres difieren,
no se deben tratar como la misma versión sin comparar paquetes, parámetros y
configuraciones.

| Paquete de la copia local | Tareas y comportamiento descritos en el archivo guardado |
|---|---|
| [ETL_01_ATENCIONES_ORACLE](../../source/repos/ETL_VentasHospitalDWCopiaSecured/ETL_01_ATENCIONES_ORACLE.dtsx) | Inicia lote `ETL_ATENCIONES_ORACLE`, obtiene `ID_CARGA`; extrae Oracle, escribe `landing.RAW_ATENCIONES` y llama a `stg.usp_ProcesarAtencionesDesdeRaw`. |
| [ETL_01_ATENCIONES_CSV](../../source/repos/ETL_VentasHospitalDWCopiaSecured/ETL_01_ATENCIONES_CSV.dtsx) | Alternativa CSV que registra lote, carga landing, marca `RAW_OK` y procesa STG. No figura como hijo del maestro guardado ni en la ejecución SSISDB del 07/12. |
| [ETL_02_CARGAR_FACT_ATENCIONES](../../source/repos/ETL_VentasHospitalDWCopiaSecured/ETL_02_CARGAR_FACT_ATENCIONES.dtsx) | Ejecuta `dbo.usp_CargarFactAtenciones` y mapea estado y conteos a variables SSIS. El paquete homónimo también figura como ejecutado correctamente en el maestro desplegado. |
| [ETL_03_CARGAR_FACT_FEL](../../source/repos/ETL_VentasHospitalDWCopiaSecured/ETL_03_CARGAR_FACT_FEL.dtsx) | Ejecuta `dbo.usp_Cargar_FACT_FEL_DETALLE`. Es parte de la copia local; no apareció entre los ejecutables del maestro en SSISDB consultado. |

### 3.3 Cómo se construyen los datos

En el maestro desplegado, primero se extraen las atenciones desde Oracle y se
registran en RAW. El procedimiento de staging las tipa y valida en STG; luego
se ejecutan las cinco dimensiones de análisis y finalmente la carga de
`FACT_ATENCIONES` resuelve sus claves dimensionales e inserta o actualiza los
hechos. En la ejecución del 07/12, los pasos registrados de este recorrido
terminaron correctamente.

FEL tiene una definición de tabla y un procedimiento de sincronización
instalados, pero su paquete aparece solo en la copia local revisada. No se
incluye FEL como rama operativa del maestro desplegado hasta encontrar
historial de ejecución que lo confirme. El maestro no muestra una tarea para
actualizar Power BI; revisar esa actualización por separado.
## 4. Inventario de archivos y función

| Ubicación | Contenido y función |
|---|---|
| `01_STAGING` | [Script de staging](../DW_HOSPITAL_SQL/01_STAGING/DW_HOSPITAL_STAGING_SQLServer2019.sql): esquemas, tablas, índices, procedimiento de validación, vistas y ejemplo de lote. |
| `02_DW` | [Estructura](../DW_HOSPITAL_SQL/02_DW/01_DW_HOSPITAL_ESTRUCTURA.sql) de cinco dimensiones y `FACT_ATENCIONES`; [carga incremental conjunta](../DW_HOSPITAL_SQL/02_DW/02_DW_HOSPITAL_CARGAR_DIMENSIONES_DESDE_STG.sql) de dimensiones desde staging. |
| `03_OPERACION` | [Invocación de la fact](../DW_HOSPITAL_SQL/03_OPERACION/01_EJECUTAR_CARGA_FACT_ATENCIONES.sql) y [validación del DW](../DW_HOSPITAL_SQL/03_OPERACION/02_VALIDAR_ESTADO_DW.sql). |
| `SP_SQL` | Consulta Oracle, cinco procedimientos de dimensión, el procedimiento de fact de atenciones y dos actualizaciones de clasificación. |
| `04_DOCUMENTACION` | Esta guía, [diseño DBML](Diseno_Modelo_Estrella_Hospital_FEL.dbml), [configuración visual del diagrama](Diseno_Modelo_Estrella_Hospital_FEL.dbdiagram), SQL FEL copiados en `DW_HOSPITAL_DDL` y [guía FEL](README_FACT_FEL_DETALLE.md). |
| `POWER_BI` | [Referencia DAX](POWER_BI/Medidas_Cubo_Seguros.dax.txt) y [referencia Power Query](POWER_BI/Consultas_Cubo_Seguros_PowerQuery.m.txt); no confirman la configuración instalada o publicada. |
| Raíz | Scripts individuales de [paciente](../DW_HOSPITAL_SQL/DIM_PACIENTE.sql), [convenio](../DW_HOSPITAL_SQL/DIM_CONVENIO.sql), [servicio](../DW_HOSPITAL_SQL/DIM_SERVICIO.sql), [fecha](../DW_HOSPITAL_SQL/DIM_FECHA.sql), [hora](../DW_HOSPITAL_SQL/DIM_HORA.sql) y [FACT_ATENCIONES](../DW_HOSPITAL_SQL/FACT_ATENCIONES.sql). Son alternativas individuales de creación/carga o estructura, no necesariamente una secuencia adicional que deba ejecutarse completa. |

El [staging completo de la raíz](../DW_HOSPITAL_SQL/DW_HOSPITAL_STAGING_SQLServer2019%20%281%29.sql)
coincide por hash con el de `01_STAGING`. El
[otro archivo de staging de la raíz](../DW_HOSPITAL_SQL/DW_HOSPITAL_STAGING_SQLServer2019.sql)
es distinto y termina durante la definición de objetos de control; no
sustituye al script completo. No se debe ejecutar cada copia o alternativa a
ciegas: primero comparar con los objetos y definiciones instaladas.

## 5. Extracción y staging de atenciones

### 5.1 Oracle y archivo de entrada

La [consulta Oracle](<../DW_HOSPITAL_SQL/SP_SQL/SELECT S1.CD_ATENDIMENTO, S1.sql>) consulta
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

El [script de estructura](../DW_HOSPITAL_SQL/02_DW/01_DW_HOSPITAL_ESTRUCTURA.sql) crea
objetos ausentes, índices únicos y seis FK de atenciones; no reconstruye una
tabla ya existente. Sus definiciones fueron reconstruidas para la entrega
descrita en el LEEME y deben contrastarse con el entorno real.

| Tabla | Qué representa | Qué permite analizar / cómo se relaciona |
|---|---|---|
| `DIM_PACIENTE` | Un paciente por código del sistema de origen; la clave del DW es `SK_PACIENTE`. | Agrupa atenciones por paciente. Incluye nombre y estado activo, por lo que contiene información personal y requiere acceso restringido. |
| `DIM_CONVENIO` | Un convenio/pagador por `CD_CONVENIO`, con clave `SK_CONVENIO`. | Segmenta atenciones por nombre, clasificación particular/seguro, país y estado. Las reglas de clasificación deben mantenerse alineadas con negocio. |
| `DIM_SERVICIO` | Un origen/tipo de atención por `CD_ORI_ATE`, con clave `SK_SERVICIO`. | Permite analizar por descripción, tipo, sede, necesidad de internamiento, categoría y estado. |
| `DIM_FECHA` | Una fila por fecha calendario; `SK_FECHA` usa formato `AAAAMMDD`. | Aporta año, mes, trimestre, semana, día, fin de semana y marca de feriado. Es compartida por ambas facts; en atenciones sirve para fecha de atención y, en una relación secundaria, fecha de alta. |
| `DIM_HORA` | Una fila por hora del día, de 0 a 23. | Agrupa atenciones por hora y franja, y puede marcar horas pico según la regla acordada. |
| `FACT_ATENCIONES` | Una atención por `SISTEMA_ORIGEN + CD_ATENDIMENTO`; `SK_ATENCION` es la PK. | Registra duración e importes de atención/cuenta, hospital, ajenos, factura, recibido, saldo, descuento y duplicata, más flags de calidad y trazabilidad. Se relaciona con paciente, convenio, servicio, hora y fecha. |
| `FACT_FEL_DETALLE` | Una línea FEL por `DteDetalle.IdDetalle`. | Registra importes y atributos del documento. Su única FK dimensional es `SK_FECHA_DTE`; no tiene FK a paciente, convenio, servicio ni a `FACT_ATENCIONES`. |

### 6.1 Inventario físico visible

En el explorador de SQL Server se observan estos objetos:

| Base de datos / esquema | Objetos visibles | Función en el proceso |
|---|---|---|
| `DW_HOSPITAL.dbo` | Cinco dimensiones, `FACT_ATENCIONES`, `FACT_FEL_DETALLE` y `sysdiagrams`. | Modelo analítico y metadatos de diagramas; `sysdiagrams` no es una dimensión de análisis. |
| `DW_HOSPITAL.dbo` | `usp_CargarDimPaciente`, `usp_CargarDimConvenio`, `usp_CargarDimServicio`, `usp_CargarDimFecha`, `usp_CargarDimHora`, `usp_CargarFactAtenciones`, `usp_Crear_FACT_FEL_DETALLE` y `usp_Cargar_FACT_FEL_DETALLE`. | Procedimientos visibles para poblar dimensiones, definir la tabla FEL y cargar los dos hechos. La captura confirma su presencia, no su definición ni una ejecución. |
| `DW_HOSPITAL_STAGING.ctl` | `ETL_CARGAS`, `ETL_ERRORES`, `ETL_LOG_DETALLE`. | Estado y conteos por lote, errores de validación y eventos ETL. |
| `DW_HOSPITAL_STAGING.landing` | `RAW_ATENCIONES`. | Conserva filas recibidas para el procesamiento de atenciones. |
| `DW_HOSPITAL_STAGING.stg` | `STG_ATENCIONES`. | Datos de atenciones tipados y validados que consume la carga de la fact. |

Este inventario procede de una vista del explorador de objetos. Para confirmar
tipos, columnas, relaciones, restricciones y versión instalada se deben
consultar las definiciones SQL del entorno; la vista no muestra el historial
de ejecución.

Las medidas de atención incluyen `DURACION_HORAS`, `VL_CUENTA_FAT`,
`VL_HOSPITAL`, `VL_AJENOS`, `VL_DESCONTO`, `VL_FACTURA`, `VL_DUPLICATA`,
`VL_RECEBIDO` y `VL_SALDO`, además de los tres flags y la trazabilidad de
carga. El procedimiento de carga descrito en la sección 8 debe comprobarse
contra la versión instalada.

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
| [usp_CargarDimPaciente](../DW_HOSPITAL_SQL/SP_SQL/dbo.usp_CargarDimPaciente.SQL) | Desde `ORACLE_MV`, inserta códigos ausentes con nombre no vacío; para varios nombres usa `MAX` del nombre recortado. No actualiza pacientes existentes. |
| [usp_CargarDimConvenio](../DW_HOSPITAL_SQL/SP_SQL/dbo.usp_CargarDimConvenio.SQL) | Rechaza nombres distintos por código tras recortar extremos; actualiza e inserta preservando SK. Código 3 es particular, los demás seguro; BUPA/PAN-AMERICAN se clasifican internacionales. |
| [usp_CargarDimServicio](../DW_HOSPITAL_SQL/SP_SQL/dbo.usp_CargarDimServicio.SQL) | Rechaza descripciones distintas por código y coincidencias con varias sedes; clasifica tipo, sede, internamiento y categoría; actualiza e inserta conservando SK. Hospital de día no requiere internamiento; bodega y Torre II se clasifican como apoyo. |
| [usp_CargarDimFecha](../DW_HOSPITAL_SQL/SP_SQL/dbo.usp_CargarDimFecha.SQL) | Inserta fechas faltantes del año actual y siguiente con feriado 0. El archivo define el mismo procedimiento dos veces; al ejecutarlo completo queda la segunda definición, que determina el día semanal con `DATEDIFF`. |
| [usp_CargarDimHora](../DW_HOSPITAL_SQL/SP_SQL/dbo.usp_CargarDimHora.SQL) | Inserta horas faltantes 0–23 con cuatro franjas y `ES_HORA_PICO = 0`. |
| [updateConvenio](../DW_HOSPITAL_SQL/SP_SQL/updateConvenio.sql) | Actualiza la clasificación y activa **todas** las filas de convenio en una transacción. No es solo lectura. |
| [updateServicio](../DW_HOSPITAL_SQL/SP_SQL/updateServicio.sql) | Actualiza tipo, sede, internamiento, categoría y activo de **todas** las filas de servicio. Sus reglas no son idénticas a las del procedimiento de servicio. |
| [Consulta Oracle](<../DW_HOSPITAL_SQL/SP_SQL/SELECT S1.CD_ATENDIMENTO, S1.sql>) | Consulta de extracción descrita en la sección 5; es SQL Oracle, no un procedimiento de SQL Server. |

Otras opciones tienen diferencias relevantes:

- La [carga conjunta de 02_DW](../DW_HOSPITAL_SQL/02_DW/02_DW_HOSPITAL_CARGAR_DIMENSIONES_DESDE_STG.sql)
  solo inserta dimensiones faltantes y no actualiza existentes. Selecciona
  el paciente de actualización más reciente, no el `MAX` del procedimiento
  individual; usa reglas propias para convenio y servicio. Genera fecha
  entre el mínimo y máximo de `DT_ATENDIMENTO` en STG y marca horas pico
  7–11 y 14–18. El procedimiento individual de hora pone pico en 0.
- Los scripts individuales de raíz crean dimensiones si faltan y cargan o
  verifican datos. Por ejemplo, convenio y servicio insertan clasificaciones
  pendientes; el de fecha cubre 2026 y el de hora asigna pico 0. El script de
  [fact de raíz](../DW_HOSPITAL_SQL/FACT_ATENCIONES.sql) solo define la tabla si no existe.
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

**Atenciones:** [03_OPERACION/01](../DW_HOSPITAL_SQL/03_OPERACION/01_EJECUTAR_CARGA_FACT_ATENCIONES.sql)
comprueba que exista `dbo.usp_CargarFactAtenciones` en `DW_HOSPITAL` y lo
ejecuta; no lo define. La definición aportada está en
[usp_CargarFactAtenciones](../DW_HOSPITAL_SQL/SP_SQL/%E2%80%8Bdbo.usp_CargarFactAtenciones.sql).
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

**Validación:** [03_OPERACION/02](../DW_HOSPITAL_SQL/03_OPERACION/02_VALIDAR_ESTADO_DW.sql)
cuenta las cinco dimensiones y `FACT_ATENCIONES` y muestra si sus FK están
deshabilitadas o no verificadas. No incluye `FACT_FEL_DETALLE`, ni valida
conteos contra los orígenes, resultados SSIS o KPI de Power BI.

## 9. Power BI y uso para KPI

### 9.1 Cubo de seguros hospitalario

El [Cubo_Seguros_HospitalUpgrade.pbix](../Cubo/Cubo_Seguros_HospitalUpgrade.pbix)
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

Se recibió un archivo de referencia DAX con 45 medidas distribuidas en
medidas base, gerencia financiera, operaciones/calidad y tarjetas de texto.
El archivo incluye su código completo y está disponible en
[Medidas_Cubo_Seguros.dax.txt](POWER_BI/Medidas_Cubo_Seguros.dax.txt). No es
una exportación del modelo: el encabezado indica que son instrucciones para
crear las medidas. Como el modelo abierto tenía 80, todavía falta confirmar
si este conjunto corresponde a ese mismo PBIX y cuáles son las otras medidas.

El PBIX guardado contiene siete páginas: Resumen Ejecutivo, Gerencia
Financiera, Seguros y Convenios, Operaciones, Cartera y Saldos, Calidad de
Datos y Aseguradoras y Laboratorios. La
[documentación previa del cubo](../Cubo/Documentacion_Proceso_Cubo_Hospitalario.md)
registra su migración, conciliaciones y decisiones históricas; los conteos de
ese documento son una fotografía del 18/11/2026, no resultados actuales.

### 9.2 Ventas por atención dinámico

El [PBIX de ventas](<../Estadisticas por ventas de atencion/VentasAtencion_Dinamico.pbix>)
y el [proyecto PBIP](<../Estadisticas por ventas de atencion/VentasAtencion_Dinamico.pbip>)
están fuera de este repositorio. El modelo abierto importa
`Estadisticas_atenciones` mediante una consulta SQL sobre la base
`ORACLE_DBAMV`, no desde `DW_HOSPITAL` ni `FACT_FEL_DETALLE`. La consulta
contiene facturas y notas de crédito/débito desde 01/01/2026 hasta el día
actual, excluye ciertos estados/series y filtra al final atenciones nulas o
cero. La [consulta guardada](<../Estadisticas por ventas de atencion/VentasAtencion_Dinamico.sql>)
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

### 9.3 Glosario de KPI observados

Las fórmulas siguientes se observaron en los metadatos de los modelos
documentados. Describen el cálculo guardado, no una aprobación financiera ni
de negocio. El resultado depende de los filtros activos y de que la carga y la
actualización del modelo hayan terminado correctamente.

| KPI | Informe y fórmula observada | Grano / filtros | Pendiente de validar |
|---|---|---|---|
| Total Atenciones | Cubo: `DISTINCTCOUNT(FACT_ATENCIONES[CD_ATENDIMENTO])`. | Atención distinta en el contexto filtrado del informe. | Alcance de sistemas y definición de atención incluida. |
| Facturación Total | Cubo: `SUM(FACT_ATENCIONES[VL_CUENTA_FAT])`. | Suma del importe de atención; aplica los filtros activos del modelo. | Moneda, tratamiento de remesas y aprobación de Finanzas. |
| Total Cobrado | Cubo: `SUM(FACT_ATENCIONES[VL_RECEBIDO])`. | Suma del importe recibido en el contexto filtrado. | Moneda, fecha de análisis y conciliación con origen. |
| Saldo Pendiente Limpio | Cubo: suma `VL_SALDO` solo para valores mayores que cero. | Omite saldos cero y negativos; no es el saldo neto total. | Aceptación de la regla y tratamiento de créditos/saldos negativos. |
| Facturado bruto / Facturación neta | Ventas: suma `MONTO_FACTURADO` / `MONTO_NETO`. | Filas de `Estadisticas_atenciones`, por período, atención y demás filtros del reporte. | Signos de notas, moneda y conciliación con Finanzas. |
| Total neto del periodo | Ventas: suma `TOTAL_MONTO_NETO`, calculado en la consulta como neto de factura más neto de nota. | Filas de la consulta de ventas dentro de los filtros del modelo. | Reglas de nota de crédito/débito y conciliación. |

El archivo de referencia del cubo contiene este catálogo de 45 medidas:

- **Base (3):** `Total Atenciones`, `Atenciones Con Saldo`,
  `Atenciones Con Discrepancia`.
- **Gerencia financiera (19):** facturación total/hospital/ajenos, monto
  facturado, cobrado, saldo total/limpio, duplicatas, descuentos, tasas de
  descuento/cobro/saldo, tickets promedio general/asegurado/particular,
  porcentajes de facturación/saldo por convenio y cobrado/facturación por
  fecha de alta. Los nombres y DAX exactos están en el archivo enlazado.
- **Operaciones y calidad (17):** conteos por hospitalización, emergencia,
  laboratorio, radiología, asegurados y particulares; porcentaje asegurado;
  promedio/mediana de estancia en hospitalización y emergencia; conteos y
  porcentajes de estancias mayores de 72 h/6 h; porcentaje de discrepancia y
  conteo de outliers de tiempo.
- **Tarjetas de texto (6):** tasas de cobro/descuento, ticket promedio,
  facturación, saldo pendiente limpio y total cobrado con formato visual.

El cubo y el informe de ventas tienen fuentes, filtros y grano distintos; sus
importes no deben compararse directamente. La moneda, el responsable nominal
de aprobación y la fecha de corte oficial de cada KPI quedan pendientes de
confirmación. No se presenta aquí ningún valor como resultado actual.

### 9.4 Interpretación y controles

Además de las medidas observadas, existen estas posibilidades de análisis;
no son automáticamente KPI oficiales ni cifras certificadas:

| Análisis posible | Datos disponibles | Precaución |
|---|---|---|
| Número de atenciones | Conteo de filas de `FACT_ATENCIONES` por fecha, servicio, convenio u hora. | Confirmar alcance de carga y unicidad; una atención no equivale a una línea FEL. |
| Importes de atención | Sumas de cuenta, hospital, ajenos, factura, recibido o saldo. | Conciliar los campos y la extracción de remesas antes de definir indicadores financieros. |
| Duración | Promedio o distribución de `DURACION_HORAS`. | Separar NULL y revisar `FLAG_OUTLIER_TIEMPO`; definir si deben excluirse. |
| Calidad | Conteos de `FLAG_SALDO_NEGATIVO`, `FLAG_DISCREPANCIA` y `FLAG_OUTLIER_TIEMPO`. | Son señales de revisión, no necesariamente errores de negocio. |
| Detalle FEL | Conteo de líneas e importes por fecha, tipo de factura y moneda. | Agrupar por `ID_MONEDA`; la carga no convierte divisas. |

Los indicadores de Calidad de Datos de atenciones se calculan con estas
reglas del staging. Son alertas para revisar registros, no conclusiones
automáticas sobre errores de negocio:

| Indicador | Regla documentada | Interpretación operativa |
|---|---|---|
| Saldo negativo | `VL_SALDO < 0`. | Revisar contra recibos, notas y reglas financieras; un valor negativo no confirma por sí solo un error. |
| Discrepancia | `ABS(VL_CUENTA_FAT - (VL_HOSPITAL + VL_AJENOS)) > 0.01`. | Diferencia mayor de un centavo entre cuenta y componentes hospital/ajenos. |
| Duración atípica | Duración menor que cero o mayor de 720 horas. | Revisar horas de atención/alta y el umbral aprobado por negocio. |
| Sin hora de alta | `HR_ALTA2` ausente; la duración queda NULL. | No equivale a una duración atípica; confirmar si la atención sigue abierta o el dato está incompleto. |

`STG_OK` no garantiza que todas las filas hayan pasado: revisar también
`FILAS_RECHAZADAS` y `ctl.ETL_ERRORES`. La captura de Calidad de Datos es una
instantánea y sus conteos no deben copiarse como estado vigente.

### 9.5 Linaje, actualización y responsables

| Salida | Linaje documentado | Modo / frecuencia | Última actualización | Responsable |
|---|---|---|---|---|
| Cubo de seguros | Oracle MV → SSIS (`ETL_00_MAESTRO`) → RAW/STG → dimensiones y `FACT_ATENCIONES` → vistas `pbi.vw_*` → modelo del cubo. | Power BI en modo Import; frecuencia por confirmar. | SSISDB: maestro exitoso el 07/12/2026 12:00; actualización publicada del PBIX pendiente. | Contacto nominal y aprobador de KPI pendientes. |
| Ventas por atención dinámico | Oracle MV → job `JOB_ETL_OracleDBAMV` → réplica `ORACLE_DBAMV` → consulta SQL `Estadisticas_atenciones` → modelo del informe. | El ETL de la réplica corre por SQL Agent; frecuencia de actualización de Power BI por confirmar. | ETL de réplica exitoso el 07/12/2026 12:12; actualización publicada del PBIX pendiente. | Contacto nominal pendiente. |
| Hecho FEL | `FEL.dbo.Dte` + `DteDetalle` → procedimiento instalado → `FACT_FEL_DETALLE` → `DIM_FECHA`. | `ETL_03` aparece en los archivos locales, pero no en el maestro ejecutado ni en el historial de paquetes FEL consultado. | Ejecución productiva no confirmada; no se halló job Agent ni registro SSISDB FEL en la consulta del 07/12/2026. | DBA/operador y responsable de negocio pendientes de identificar. |

En los dos modelos de Power BI revisados no se observó `FACT_FEL_DETALLE`;
no se documenta un informe consumidor de esa fact. La última actualización,
frecuencia y responsables solo se deben completar con evidencia de Power BI
Service/SSISDB y confirmación de los responsables.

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

### 9.6 Referencia de Power Query y diferencias por resolver

El archivo [Consultas_Cubo_Seguros_PowerQuery.m.txt](POWER_BI/Consultas_Cubo_Seguros_PowerQuery.m.txt)
contiene bloques para seis consultas: `RAW_VentasHospital`,
`FACT_ATENCIONES`, `DIM_CONVENIO`, `DIM_SERVICIO`, `DIM_FECHA` y `DIM_HORA`.
Es una receta de consultas entregada para crear en Power BI Desktop; no se ha
confirmado como el Power Query guardado en el PBIX abierto o publicado. El
PBIX vigente consulta la base de datos limpia y muestra los resultados con
medidas DAX. El linaje observado en el modelo identifica `DW_HOSPITAL` y las
vistas `pbi.vw_*`; la receta CSV se conserva como referencia separada.

| Tema | Lo que expresa el archivo | Qué falta confirmar antes de tratarlo como vigente |
|---|---|---|
| Origen y linaje vigente | El PBIX actual consulta la base de datos limpia; los metadatos revisados identifican vistas `pbi.vw_*` de `DW_HOSPITAL`, cuyos resultados alimentan las medidas DAX. | Para que otro equipo pueda reproducir la conexión, registrar el nombre del servidor, base, vistas/consulta exactas y configuración publicada, sin incluir credenciales. |
| Receta Power Query CSV | Lee `ventasHospital.csv`, delimitado por punto y coma, desde una ruta fija local y transforma el CSV directamente en tablas del modelo. | Es una referencia separada; no describe el origen del PBIX actual. No usarla para documentar la configuración productiva. |
| Atenciones distintas | Las medidas cuentan `DISTINCTCOUNT(CD_ATENDIMENTO)`. | Confirmar que el código es único en todo el modelo o filtrar también por `SISTEMA_ORIGEN`. |
| Convenios | El código 3 se marca particular; los demás, seguro. BUPA/PAN-AMERICAN se etiquetan internacionales y el resto Guatemala. | Validar la lista y las reglas con Finanzas; son clasificaciones escritas en la consulta. |
| Servicios | El tipo y sede se asignan buscando textos dentro de `DS_ORI_ATE`; internamiento depende del tipo hospitalización. | Aprobar catálogo, prioridad de reglas y tratamiento de descripciones no reconocidas. |
| Fecha y hora | `DIM_FECHA` cubre solo 2026 y lleva una lista fija de feriados; `DIM_HORA` define pico de 07–11 y 14–18. | Acordar calendario oficial, rango futuro, semana del año y criterio de hora pico; las horas pico difieren de otras alternativas documentadas. |
| Duración y umbrales | La consulta calcula duración desde atención hasta alta; el DAX excluye outliers y aplica umbrales de 72 h para hospitalización y 6 h para emergencia. | Confirmar precisión, umbrales, servicios incluidos y aprobación de Operaciones. |
| Denominadores | Las tasas usan `DIVIDE(..., ..., 0)` y devuelven cero si el denominador está vacío o es cero. | Confirmar si cero debe distinguirse de un dato no disponible. |
| Moneda | Seis medidas de texto anteponen `Q` al importe. | Confirmar moneda y conversión en la fuente; el formato visual no demuestra que todos los valores estén en quetzales. |
| Datos personales | La consulta `RAW_VentasHospital` incluye `NM_PACIENTE`. | Confirmar que la consulta auxiliar no se carga al modelo y restringir el acceso al CSV y a los datos importados. |

Las medidas de atención cuentan `CD_ATENDIMENTO` sin incorporar
`SISTEMA_ORIGEN` en el `DISTINCTCOUNT`; confirmar unicidad del código en el
modelo. Las tasas, filtros particulares/asegurados y los umbrales son reglas
codificadas en el DAX y requieren aprobación de los dueños de negocio.

El linaje actual se documenta como consulta a la base limpia de
`DW_HOSPITAL`, cuyos resultados usa el modelo junto con las medidas DAX. La
consulta CSV se conserva como receta alternativa y no se presenta como fuente
productiva. Queda por registrar el texto exacto de la consulta y la vista de
conexión publicada para completar la trazabilidad reproducible.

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

### 10.1 Seguimiento operativo y guía de diagnóstico

El siguiente estado corresponde a los historiales consultados el 07/12/2026;
no es un monitor en tiempo real:

| Proceso | Evidencia que debe revisarse | Estado documentado |
|---|---|---|
| Atenciones: ETL_01, dimensiones y ETL_02 | `SSISDB.catalog.executions` y estadísticas de ejecutables; validar lote/conteos en `ctl.ETL_CARGAS` y errores en `ctl.ETL_ERRORES`. | `ETL_00_MAESTRO.dtsx` exitoso el 07/12/2026 12:00; sus 14 ejecutables terminaron con resultado exitoso. Del 01/12 al 07/12: 9 exitosas y 12 fallidas; última falla 04/12 12:00. |
| Réplica Oracle: `ETL_CARGAR_ORACLE_DBAMV` | Job `JOB_ETL_OracleDBAMV` e historial SSISDB del paquete. | Exitoso el 07/12/2026 12:12; 5 de 5 ejecuciones del 01/12 al 07/12 fueron exitosas. |
| FEL: ETL_03 | Historial en SSISDB, jobs Agent y carga `ETL_FACT_FEL` con conteos/eliminaciones en control ETL. | Sin ejecución SSISDB ni job Agent FEL encontrado en la consulta del 07/12/2026; estado operativo sin confirmar. |
| Cubo de seguros | Historial de actualización del modelo publicado y su fecha de corte. | Actualización del PBIX publicada y frecuencia pendientes; el ETL de atenciones sí terminó correctamente. |
| Ventas dinámico | Historial de actualización del modelo y vigencia de la réplica `ORACLE_DBAMV`. | Actualización de Power BI pendiente; job de actualización de la réplica exitoso el 07/12/2026. |

Guía inicial ante incidencias, sin sustituir el procedimiento interno aprobado:

| Síntoma | Revisión inicial | Escalamiento |
|---|---|---|
| Falla una carga SSIS | Registrar paquete, entorno, hora, `ID_CARGA`, estado y mensaje; comparar con el historial de SSISDB y la configuración efectiva. | Operación ETL y DBA; contactos nominales pendientes. No reintentar hasta entender la etapa fallida. |
| Lote queda `STG_OK` con rechazos o sin filas en la fact | Revisar conteos, `ctl.ETL_ERRORES`, dimensiones faltantes y las fechas relacionadas con los `INNER JOIN` de la carga. | Responsable de DW/ETL y dueño de datos. Evitar incluir datos personales en evidencias. |
| La carga FEL informa muchas eliminaciones o caída fuerte de filas | Detener nuevos reintentos y comprobar integridad/completitud de la fuente filtrada y la misma ventana de corte. | DBA y responsable FEL/Finanzas antes de ejecutar otra sincronización. |
| Informe desactualizado o diferente de la fuente | Confirmar fecha y resultado de actualización, filtros, modo Import, fuente efectiva y estado de la réplica cuando corresponda. | Responsable del modelo Power BI, equipo ETL y Finanzas para conciliaciones. |

Los nombres, teléfonos y canales de escalamiento deben añadirse después de
confirmarlos con el hospital; no se inventan en esta guía.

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

El 07/12/2026 se consultaron los historiales de SQL Server Agent y SSISDB en
modo de solo lectura. La sección 3 resume las ejecuciones vistas: el maestro de
atenciones y la carga de la réplica Oracle terminaron correctamente ese día,
pero el período consultado también contiene fallos anteriores del maestro. No
se lanzaron cargas manualmente. Los puntos restantes son validaciones
pendientes, no defectos confirmados; registrar fuente, fecha, entorno,
resultado y responsable cuando se cierren.

1. **Paquete desplegado y configuración SSIS:** SSISDB registra el proyecto
   `ETL_VentasHospitalDW` y el paquete `ETL_00_MAESTRO.dtsx`; la fuente local
   consultada pertenece a `ETL_VentasHospitalDWCopiaSecured`. Comparar ambos
   artefactos, parámetros, configuración efectiva y permisos antes de
   tratarlos como la misma versión. La rama FEL de la copia local no aparece
   en la ejecución desplegada observada.
2. **Versiones instaladas:** contrastar procedimientos de `SP_SQL`,
   `DW_HOSPITAL_DDL` y alternativas individuales/conjuntas de dimensiones
   contra las definiciones instaladas en SQL Server. Registrar diferencias
   sin divulgar credenciales y confirmar con el DBA qué versión está vigente.
3. **Conciliación de extracción Oracle:** en la rama de remesas del `UNION
   ALL` descrita en 5.1, contrastar las posiciones de los importes con
   Finanzas mediante casos individuales y de remesa, a una misma fecha de
   corte. Acordar además cómo se actualizan registros antiguos fuera de la
   ventana de 30 días. La observación del código no confirma un error
   financiero ni cuantifica su impacto.
4. **Completitud y calidad de atenciones:** por lote, comparar RAW, STG,
   dimensiones y fact; revisar rechazos, filas sin dimensiones, atenciones
   sin fact y altas sin fecha. Usar los controles de la sección 10 y
   complementar con evidencia de ejecución autorizada.
5. **Conciliación y operación FEL:** no se encontró job Agent ni ejecución
   de paquete FEL en SSISDB en la consulta del 07/12/2026; esto no descarta
   una ejecución manual o por otra vía. Antes de programar/ejecutar la carga,
   contrastar `ID_DETALLE`, filtros,
   importes y clasificaciones de las dos ramas del script 02 con la fuente
   FEL para la misma ventana de corte. Revisar fechas, moneda, anulaciones,
   inserciones, actualizaciones y eliminaciones. La protección contra fuente
   vacía no detecta una fuente incompleta pero no vacía; coordinar con el DBA
   antes de cualquier carga.
6. **KPI, actualización y seguridad de Power BI:** comparar modelos abiertos,
   guardados y publicados; validar las referencias DAX y Power Query de 9.6
   contra el PBIX/modelo instalado, y documentar grano, filtros, moneda,
   última actualización, permisos y aprobación de negocio. Revisar también el
   PBIP/modelo y SQL de ventas, así como el estado de la réplica `ORACLE_DBAMV`
   con sus responsables. Los informes tienen orígenes y filtros distintos;
   las capturas no certifican KPI actuales o aprobados.
7. **Reglas operativas:** confirmar con negocio el calendario oficial de
   feriados, los criterios de horas pico, la precisión de duración y los
   umbrales DAX de estancia. Las referencias de fechas contienen una lista
   fija de feriados 2026; eso no equivale al calendario oficial. Las reglas
   documentadas requieren aprobación del responsable correspondiente.
8. **Capturas y trazabilidad visual:** la captura de «Calidad de Datos» se
   incluye en la galería como referencia visual. Las capturas no son datos en
   vivo ni certifican resultados actuales; revisar su contenido antes de
   distribuir la documentación fuera del uso local previsto.

No ejecutar cargas, alterar bases ni acceder a entornos productivos sin
autorización explícita. No trasladar credenciales ni datos personales a
nuevos archivos. Los paquetes, capturas, modelos y SQL pueden contener
información interna: revisar su contenido antes de compartirlos.

## 12. Registro de versión y vigencia

| Elemento | Registro actual |
|---|---|
| Revisión de esta documentación | 07/12/2026; incluye una consulta de solo lectura a SQL Agent y SSISDB. No acredita todas las configuraciones productivas ni la actualización de Power BI. |
| Identificador de paquete desplegado | SSISDB: carpeta `Finanzas`, proyecto `ETL_VentasHospitalDW`, paquete `ETL_00_MAESTRO.dtsx`; versión/binario y configuración efectiva pendientes de comparar con la fuente local. |
| Versión instalada de procedimientos SQL | Pendiente de cotejar con la instancia y el DBA responsable. |
| Versión de modelos publicados en Power BI | Workspace, versión y fecha de actualización pendientes de confirmar. |
| Referencias DAX y Power Query recibidas | Copias documentales incluidas en `POWER_BI/`; su presencia no confirma que estén instaladas en el modelo. |
| Entorno validado y responsable de aprobación | Pendientes de identificar para cada ambiente y KPI. |

Al liberar una modificación, registrar el identificador de commit o etiqueta,
los archivos incluidos, el entorno de destino, la fecha de despliegue y quién
validó el resultado. Mantener separados los cambios en archivos locales, los
despliegues SSIS/SQL y las versiones publicadas de Power BI.
