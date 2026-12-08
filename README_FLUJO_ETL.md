# Cómo evolucionó y funciona el proceso ETL

Esta vista cuenta la evolución del trabajo desde el primer informe en Power BI
hasta la carga automatizada que hoy aparece en SSISDB. Separa el prototipo
histórico, los archivos de referencia, el proceso desplegado y las cargas cuyo
modo de ejecución todavía no se ha confirmado.

## 1. De un informe inicial a un proceso repetible

### Primera etapa: CSV y Power BI

El trabajo comenzó con un archivo CSV exportado desde Oracle. Power BI usó ese
archivo como entrada: Power Query preparó y transformó los datos, se
construyeron medidas DAX y luego las páginas y gráficos del informe. Se
presentaron las primeras vistas y se identificaron ajustes visuales y de
contenido pendientes.

Las referencias de [Power Query](POWER_BI/Consultas_Cubo_Seguros_PowerQuery.m.txt)
y [medidas DAX](POWER_BI/Medidas_Cubo_Seguros.dax.txt) conservan parte de esa
lógica. No son, por sí solas, prueba de la configuración actual del modelo
publicado. En particular, la receta que lee `ventasHospital.csv` es una
alternativa histórica y no describe el origen que se observó en el PBIX vigente.

### Cambio de enfoque: integrar con SSIS y SQL Server

Después se pidió que la preparación de datos ocurriera antes de Power BI y de
forma repetible. El trabajo pasó a organizarse en paquetes SSIS, tablas de
control, una zona RAW, una zona STG tipada y validada, procedimientos SQL para
las dimensiones y una tabla de hechos. Así, Power BI pudo enfocarse en el
modelo, las medidas y la visualización, en lugar de ser el único lugar donde
ocurren las transformaciones.

El proyecto conserva una alternativa de SSIS para CSV, pero **el maestro
desplegado que se verificó no la usa**: el paquete ejecutado consulta Oracle
directamente. Por eso, el CSV explica el origen del prototipo y una ruta
alternativa, no una dependencia del proceso que hoy se observa en producción.

## 2. Recorrido de atenciones, paso a paso

![Diagrama visual del flujo ETL y sus circuitos de datos](sitio/arquitectura-general.svg)

### Mapa de linaje y estado de evidencia

La tabla resume lo que describen los archivos locales y lo que se pudo observar
en SQL Server. **Diseño local** no significa que la misma definición esté
instalada; **ejecución observada** es una fotografía del historial, no una
garantía de que el dato siga actualizado.

| Objeto / grano | Linaje según el diseño local | Despliegue o ejecución observada |
|---|---|---|
| Consulta de atenciones / una fila agregada por atención y sus dimensiones de salida | La consulta Oracle lee `DBAMV.ATENDIME` y sus relaciones de facturación, paciente, convenio y origen; produce columnas de atención e importes. Aplica una ventana móvil de 30 días. | **Ejecución:** el maestro SSISDB 165 terminó correctamente el 08/12/2026. **Pendiente:** comparar la consulta guardada con la versión desplegada para confirmar equivalencia exacta. |
| `landing.RAW_ATENCIONES` / una fila recibida por lote y número de fila | El extracto Oracle se escribe como columnas RAW de texto, junto con `ID_CARGA` y `NUMERO_FILA`. El esquema también admite la ruta CSV histórica. | **Ejecución:** el lote 83 registró 13,925 filas RAW y válidas, sin rechazos. La carga observada usó el paquete Oracle; no demuestra que la alternativa CSV se haya ejecutado. |
| `stg.STG_ATENCIONES` / una fila vigente por `SISTEMA_ORIGEN + CD_ATENDIMENTO` | Las filas RAW pasan por conversión de tipos, validación, registro de errores, deduplicación y hash antes de quedar en STG; se insertan nuevas atenciones y se actualizan las que cambiaron. | **Ejecución:** el lote 83 terminó `STG_OK`, con 42 inserciones, 3 actualizaciones y 0 rechazadas. Las definiciones del repositorio deben cotejarse con las instaladas. |
| `DIM_PACIENTE`, `DIM_CONVENIO`, `DIM_SERVICIO` | STG aporta códigos y nombres de paciente, convenio y servicio; los cargadores generan claves sustitutas y atributos calculados para las dimensiones. | **Diseño local:** procedimientos individuales en `SP_SQL`. **Ejecución:** las tareas del maestro del 08/12 terminaron correctamente según SSISDB; no se cotejaron aquí las definiciones físicas de cada dimensión. |
| `DIM_FECHA` y `DIM_HORA` | `DIM_FECHA` genera el calendario desde el año actual hasta el siguiente; `DIM_HORA` genera las 24 horas. La fact resuelve sus claves a partir de las fechas y hora de atención. | **Diseño local:** procedimientos `usp_CargarDimFecha` y `usp_CargarDimHora`. **Ejecución:** incluidas en el recorrido del maestro exitoso; no se validó la cobertura física actual del calendario. |
| `FACT_ATENCIONES` / una fila por `SISTEMA_ORIGEN + CD_ATENDIMENTO` según el procedimiento local | La carga resuelve claves con STG y dimensiones, calcula fechas, importes, duración e indicadores de calidad y publica datos en la fact; las vistas `pbi.vw_*` alimentan el modelo Power BI. | **Ejecución:** el paquete de atenciones aparece en el maestro exitoso. El lote 83 no equivale a un conteo conciliado de la fact; tampoco se consultó la última actualización publicada de Power BI. |
| Modelo de Power BI / modelo semántico y medidas | El modelo revisado en modo Import consume vistas `DW_HOSPITAL.pbi.vw_*` y contiene medidas DAX, KPI y visualizaciones. El CSV y las consultas Power Query/DAX guardadas corresponden a referencias históricas, no prueban la configuración publicada actual. | **Evidencia disponible:** la documentación registra la revisión del PBIX local. **Pendiente:** no se consultó el historial de actualización de Power BI Service ni se cotejó el PBIX publicado. |
| `FACT_FEL_DETALLE` / una fila por `DteDetalle.IdDetalle` | El procedimiento local procesa `FEL.dbo.Dte` y `DteDetalle` para producir la fact; en este diseño solo comparte `DIM_FECHA` y no deriva de STG de atenciones. | **Ejecución:** dos lotes `FACT_OK` el 04/12/2026. **No demostrado:** que el paquete FEL esté automatizado en el maestro SSISDB o que se ejecute periódicamente. |
| `VentasAtencion_Dinamico` / consulta aparte | El job mantiene la réplica `ORACLE_DBAMV` desde Oracle MV; una consulta SQL alimenta el modelo Power BI. Esta consulta no consume las facts del DW. | **Ejecución:** se observó un job de actualización de la réplica; su actualización no prueba que el modelo Power BI se haya actualizado. |

### 2.1 Extracción y control del lote

En el flujo desplegado, `ETL_01_ATENCIONES_ORACLE` ejecuta la extracción desde
Oracle MV. La consulta Oracle documentada usa una ventana móvil de 30 días
para las atenciones; no debe interpretarse como una recarga
histórica completa. La conexión CSV sigue disponible en los archivos del
proyecto como paquete alternativo, pero no aparece como hijo del maestro
desplegado consultado.

El paquete abre un lote en `DW_HOSPITAL_STAGING.ctl.ETL_CARGAS`. El
identificador `ID_CARGA` enlaza el lote con las filas recibidas, errores y
mensajes. Las tablas de control registran estado, conteos y errores para poder
seguir una ejecución sin depender solo del mensaje general de SSIS.

### 2.2 Recepción sin alterar el dato de origen

Las filas se escriben en `landing.RAW_ATENCIONES`. Allí los campos de negocio
se guardan como texto, junto con `ID_CARGA` y `NUMERO_FILA`. Esta capa conserva
lo recibido y permite rastrear una fila hasta su lote antes de convertirla.

El esquema y el procedimiento actuales documentan el origen histórico como
CSV, pero el mismo RAW también recibe el flujo extraído directamente por el
paquete Oracle. La ruta de entrada no cambia la función de la capa: preservar
la fila recibida para validarla después.

### 2.3 Conversión, validación e historial en STG

`stg.usp_ProcesarAtencionesDesdeRaw` recorta espacios y convierte códigos,
fechas, horas e importes a tipos SQL. Las filas con datos obligatorios
inválidos o formatos que no se pueden interpretar quedan registradas en
`ctl.ETL_ERRORES`; las filas inválidas no pasan a STG. También detecta
atenciones duplicadas dentro del mismo lote y conserva la fila de mayor
`NUMERO_FILA`.

Para los registros válidos, el procedimiento calcula duración, indicadores de
saldo negativo, discrepancia entre cuenta, hospital y ajenos, y tiempos
atípicos. Calcula además un hash del contenido. `stg.STG_ATENCIONES` conserva
una fila vigente por `SISTEMA_ORIGEN + CD_ATENDIMENTO`: actualiza solo si
cambió el contenido e inserta una atención nueva. No elimina de STG las
atenciones que no llegaron en una extracción posterior.

Al finalizar, el lote cambia a `STG_OK` y registra filas RAW, válidas,
insertadas, actualizadas y rechazadas. Las fechas `datetime2` de control y
recepción se generan con `SYSUTCDATETIME()`; se guardan en UTC sin un
desplazamiento horario dentro del dato.

### 2.4 Dimensiones y hecho

Después de procesar STG, el maestro ejecuta los cargadores de
`DIM_PACIENTE`, `DIM_CONVENIO`, `DIM_SERVICIO`, `DIM_FECHA` y `DIM_HORA`. Las
dimensiones convierten códigos de negocio en claves sustitutas para agrupar
atenciones por paciente, pagador/convenio, tipo de servicio, fecha y hora.
Las reglas de clasificación de convenio, servicio, calendario y horas deben
validarse con negocio; los SQL del repositorio contienen alternativas que no
son todas equivalentes a las definiciones instaladas.

`ETL_02_CARGAR_FACT_ATENCIONES` llama a `dbo.usp_CargarFactAtenciones`. La
carga relaciona STG con las dimensiones, actualiza atenciones existentes e
inserta las nuevas en `DW_HOSPITAL.dbo.FACT_ATENCIONES`. La clave de negocio
es el origen más el código de atención; la fact guarda las claves de las
dimensiones, medidas financieras, duración, indicadores de calidad y el
`ID_CARGA_ULTIMA` que permite rastrear la última carga que la modificó.

La versión local del procedimiento usa `INNER JOIN` para varias dimensiones.
Si falta una correspondencia, esa atención puede no llegar a la fact; por eso
un resultado exitoso del paquete no sustituye la conciliación de conteos
entre STG y la fact. La carga actualiza e inserta; no elimina de la fact las
filas ausentes de STG.

### 2.5 Consumo en Power BI

El cubo de seguros consume vistas `pbi.vw_*` de `DW_HOSPITAL` y el modelo
revisado trabaja en modo Import. Las medidas DAX y las páginas visuales
convierten esas tablas en KPI e informes. La actualización del ETL y la
actualización publicada de Power BI son operaciones distintas: que SSIS
termine correctamente no demuestra que el PBIX se haya actualizado.

El informe **Ventas por atención dinámico** es otra ruta: una carga aparte
actualiza la réplica `ORACLE_DBAMV`, y una consulta SQL alimenta ese modelo.
No consume `FACT_ATENCIONES` ni `FACT_FEL_DETALLE`; sus resultados deben
validarse contra su propia fuente y fecha de actualización.

## 3. FEL: procedimiento ejecutado, automatización no confirmada

`FACT_FEL_DETALLE` representa líneas de facturación electrónica y no es una
extensión de `FACT_ATENCIONES`. El paquete `ETL_03_CARGAR_FACT_FEL` aparece en
la copia local, pero no en los pasos del maestro desplegado ni en los
historiales consultados de SQL Server Agent y SSISDB.

Sí hay evidencia de que el procedimiento FEL se ejecutó: `ctl.ETL_CARGAS`
registra dos lotes `FACT_OK` del 04/12/2026 para `ETL_FACT_FEL`, ambos con
1,772,573 filas leídas y válidas. El primero registró 1,772,573 inserciones;
el segundo, cero inserciones y cero actualizaciones. El mensaje de ambos lotes
registra cero detalles eliminados. Esos registros no identifican por sí mismos
si la ejecución fue manual o desde otro mecanismo. Por tanto, el hecho está
cargado y el procedimiento dejó control, pero **su orquestación automática en
el maestro actual no está demostrada**.

La fact FEL comparte `DIM_FECHA` con el modelo hospitalario, pero tiene un
grano y reglas propios. La [guía FEL](README_FACT_FEL_DETALLE.md) detalla sus
filtros, columnas, validaciones y el riesgo de eliminar filas que ya no
aparezcan en la fuente seleccionada.

## 4. Evidencia operativa consultada

Consulta de solo lectura al servidor SQL Server el **08/12/2026 a las 09:26,
hora de Guatemala (UTC-06:00)**:

| Evidencia | Resultado observado |
|---|---|
| SSISDB, ejecución 165 de `ETL_VentasHospitalDW / ETL_00_MAESTRO.dtsx` | Inició el 08/12 a las 07:00 y terminó correctamente. Sus 14 estadísticas de ejecutables terminaron con resultado exitoso. No aparece una tarea FEL en ese recorrido. |
| Control STG, lote 83 (`ETL_ATENCIONES_ORACLE`) | `STG_OK`; 13,925 filas RAW y válidas, 42 inserciones, 3 actualizaciones y 0 rechazadas. La hora UTC sin zona del control corresponde a aproximadamente 07:00 local. |
| Almacén STG consultado | 2,207,885 filas acumuladas en `RAW_ATENCIONES`; 167,957 atenciones vigentes en `STG_ATENCIONES`. La tabla STG va del 02/01/2026 al 08/12/2026 en fecha de atención; no implica que cada extracción vuelva a leer todo ese intervalo. |
| Control FEL | Dos lotes `FACT_OK` el 04/12, con 1,772,573 filas válidas y 0 eliminaciones reportadas cada uno; no se halló un job Agent FEL ni una ejecución FEL en SSISDB en esta consulta. |
| Actualización de Power BI | No se consultó el historial del servicio Power BI; no se afirma que los informes publicados estén actualizados. |

Es una fotografía puntual, no un monitor en vivo. Las marcas de tiempo de
SSISDB incluyen el desplazamiento `-06:00`; los campos `datetime2` de control
se almacenan como UTC sin zona. Al comparar ambas fuentes, normalizar primero
la zona horaria.

## 5. Archivos para seguir el recorrido

| Etapa | Referencia |
|---|---|
| Diseño de landing, RAW, control, STG y validación | [Script de staging](01_STAGING/DW_HOSPITAL_STAGING_SQLServer2019.sql) |
| Estructura de dimensiones y hechos | [Estructura del DW](02_DW/01_DW_HOSPITAL_ESTRUCTURA.sql) |
| Alternativa de carga conjunta de dimensiones desde STG | [Carga de dimensiones](02_DW/02_DW_HOSPITAL_CARGAR_DIMENSIONES_DESDE_STG.sql) |
| Cargadores locales de dimensiones | [Paciente](SP_SQL/dbo.usp_CargarDimPaciente.SQL), [convenio](SP_SQL/dbo.usp_CargarDimConvenio.SQL), [servicio](SP_SQL/dbo.usp_CargarDimServicio.SQL), [fecha](SP_SQL/dbo.usp_CargarDimFecha.SQL) y [hora](SP_SQL/dbo.usp_CargarDimHora.SQL) |
| Consultas y medidas de la etapa de Power BI | [Power Query](POWER_BI/Consultas_Cubo_Seguros_PowerQuery.m.txt) · [DAX](POWER_BI/Medidas_Cubo_Seguros.dax.txt) |
| Flujo operativo y límites del modelo | [Guía del proyecto](README_PROYECTO_DW_SSIS_POWER_BI.md) |
| Reglas del hecho FEL | [Guía FEL](README_FACT_FEL_DETALLE.md) |

Los archivos de paquetes SSIS guardados localmente no bastan para afirmar
que sean la misma versión que está desplegada. Para una reproducción exacta,
comparar paquete, configuración efectiva y definiciones de procedimientos
instaladas antes de modificar o ejecutar cargas.
