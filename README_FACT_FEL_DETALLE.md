# Documentación de FACT_FEL_DETALLE

Para el flujo completo de Oracle, staging, SSIS, modelo estrella y Power BI,
consulte la [guía general del proyecto](README_PROYECTO_DW_SSIS_POWER_BI.md).

## 1. Objetivo y alcance

Esta carpeta conserva el diseño y los scripts utilizados para incorporar el
detalle de facturación electrónica FEL al data warehouse hospitalario. Esta
guía describe lo que hacen los archivos, sus dependencias y cómo comprobar el
resultado. El explorador SQL muestra instalada la tabla y el procedimiento de
carga. Sin embargo, en la consulta de SQL Agent/SSISDB del 07/12/2026 no se
encontró un job ni una ejecución del paquete FEL; el `ETL_03` local tampoco
apareció en el maestro desplegado consultado. Por tanto, el código instalado
está presente, pero su operación automática no quedó confirmada.

La fact FEL es independiente de `FACT_ATENCIONES`: representa líneas de
documentos FEL, no atenciones. Ambas comparten `DIM_FECHA`, pero no existe una
relación directa entre las dos tablas de hechos. No se debe inferir que una
línea FEL corresponda a una atención sin una regla de enlace validada.

## 2. Archivos y procedencia

Se copiaron los siguientes archivos de `EquipoHCM`, conservando su contenido:

| Archivo en esta carpeta | Procedencia | Función |
|---|---|---|
| [Diseño DBML](Diseno_Modelo_Estrella_Hospital_FEL.dbml) | `EquipoHCM\Diseno_Modelo_Estrella_Hospital_FEL.dbml` | Tablas, campos, notas y relaciones del modelo. |
| [Diseño de diagrama](Diseno_Modelo_Estrella_Hospital_FEL.dbdiagram) | `EquipoHCM\Diseno_Modelo_Estrella_Hospital_FEL.dbdiagram` | Configuración visual y posiciones del diagrama; se complementa con el DBML. |
| [01: procedimiento de creación](DW_HOSPITAL_DDL/01_Crear_Procedimiento_FACT_FEL_DETALLE.sql) | `EquipoHCM\sql\DW_HOSPITAL_DDL` | Define el procedimiento que crea la fact y su FK a fecha. |
| [02: procedimiento de carga](DW_HOSPITAL_DDL/02_Crear_Procedimiento_Cargar_FACT_FEL_DETALLE.sql) | `EquipoHCM\sql\DW_HOSPITAL_DDL` | Define el procedimiento de sincronización histórica FEL. |
| [03: ampliación de fechas](DW_HOSPITAL_DDL/03_Ampliar_DIM_FECHA_2018_2027.sql) | `EquipoHCM\sql\DW_HOSPITAL_DDL` | Inserta fechas faltantes entre 2018 y 2027. |
| [04: estado FACT_OK](DW_HOSPITAL_DDL/04_Agregar_FACT_OK_Control_ETL.sql) | `EquipoHCM\sql\DW_HOSPITAL_DDL` | Ajusta el CHECK de estados de control ETL. |
| [05: ajuste de convenio](DW_HOSPITAL_DDL/05_Ajustar_Procedimiento_Cargar_DIM_CONVENIO.sql) | `EquipoHCM\sql\DW_HOSPITAL_DDL` | Define una versión de carga de convenios que normaliza espacios. |

El DBML es la descripción del modelo y el archivo `.dbdiagram` guarda su
presentación. Para el esquema físico y los tipos exactos, prevalecen los SQL
aplicables y la inspección de la base: el diseño es conceptual. Por ejemplo,
en el DBML aparece `ES_FIN_DE_SEMANA`, mientras que los scripts de
`DIM_FECHA` usan `ES_FIN_SEMANA`; también hay tipos simplificados en el
diagrama. `sysdiagrams` figura en el diseño como metadato de SQL Server y no
es una tabla analítica del modelo.

La estructura previa de dimensiones y `FACT_ATENCIONES` está en
[estructura DW](../DW_HOSPITAL_SQL/02_DW/01_DW_HOSPITAL_ESTRUCTURA.sql) y el control ETL base
en [staging](../DW_HOSPITAL_SQL/01_STAGING/DW_HOSPITAL_STAGING_SQLServer2019.sql). La guía
general y sus limitaciones están en [LEEME.txt](../DW_HOSPITAL_SQL/LEEME.txt).

## 3. Modelo y grano

```text
FEL.dbo.Dte (cabecera) -- IdDte --> FEL.dbo.DteDetalle (líneas)
                                            |
                                            v
                              dbo.FACT_FEL_DETALLE
                                            |
                                  SK_FECHA_DTE (muchos)
                                            |
                                  SK_FECHA (uno)
                                            v
                                    dbo.DIM_FECHA
```

El grano es **una fila por `DteDetalle.IdDetalle` seleccionado**.
`ID_DETALLE` es la clave primaria de la fact, no una identidad generada por
el DW. `ID_DTE` y `LINEA` permiten identificar la cabecera y la línea de
origen. La única FK creada por el procedimiento es
`SK_FECHA_DTE -> DIM_FECHA.SK_FECHA`, obtenida comparando la fecha sin hora de
`Dte.FechaDte` con `DIM_FECHA.FECHA`.

La descripción, cliente, NIT, convenio y establecimiento se guardan como
atributos de texto en la fact. `NM_CONVENIO` no es una FK a `DIM_CONVENIO`;
`ORIGEN_ATENCION` es una etiqueta, no una relación a una atención; y
`DS_GRU_FAT` procede de `DteDetalle.Descripcion`, sin asumir que represente
un grupo de facturación Oracle. `ID_CARGA` identifica el registro de
auditoría, pero el script no crea una FK hacia staging.

## 4. Campos de la fact

La definición física completa está en el script 01. Los campos se agrupan así:

| Campos | Origen o significado |
|---|---|
| `ID_DETALLE`, `ID_DTE`, `LINEA` | Identificadores de la línea y cabecera FEL. |
| `SK_FECHA_DTE`, `FECHA_DTE` | Clave de dimensión y fecha/hora original del documento. |
| `SERIE_DTE`, `NUMERO_DTE`, `DOCUMENTO`, `UUID` | Identificadores del documento; `DOCUMENTO` concatena serie, guion y número. Si alguno de los dos componentes es NULL, la concatenación puede ser NULL. |
| `ID_TIPO_DOCUMENTO`, `ID_MONEDA`, `TIPO_CAMBIO` | Tipo documental y datos de moneda provenientes de la cabecera. |
| `TIPO_FACTURA`, `ORIGEN_ATENCION`, `NM_CONVENIO`, `ESTABLECIMIENTO_SAT` | Clasificaciones calculadas por la consulta, detalladas abajo. |
| `CLIENTE`, `NIT_CLIENTE` | Datos de la cabecera FEL. |
| `DS_GRU_FAT` | Descripción de la línea FEL. |
| `SUBTOTAL`, `MONTO_SIN_IMPUESTO` | Importes con la regla de signo aplicada. |
| `SUBTOTAL_ORIGEN`, `MONTO_SIN_IMPUESTO_ORIGEN` | Importes originales de la línea, antes de aplicar esa regla. |
| `ID_CARGA`, `FECHA_CARGA` | Carga y fecha de inserción o última modificación de la fila. Las filas sin cambios conservan su auditoría anterior. |

Los importes son `decimal(18,2)`. Se conserva `ID_MONEDA` y el tipo de cambio,
pero el procedimiento **no convierte monedas**: los totales deben separarse
por moneda, salvo que se acuerde y aplique una conversión independiente.

## 5. Reglas de selección y transformación

El procedimiento une `FEL.dbo.Dte` con `FEL.dbo.DteDetalle` por `IdDte` y
forma la fuente con dos consultas unidas mediante `UNION ALL`:

| Regla | CHM / parqueo | HCM |
|---|---|---|
| Documento | `SerieDocumento = 'HN1'` | `SerieDocumento <> 'HN1'` |
| Exclusión de pruebas en `SerieDte` | `NOT LIKE '%**PRUEBAS**%'` | `NOT LIKE '%PRUEBA%'` |
| `TIPO_FACTURA` | `CHM` | `HCM` |
| `ORIGEN_ATENCION` | Cadena vacía | `HOSPITALIZACION CENTRAL` |
| `NM_CONVENIO` | Cadena vacía | Lista fija de NIT del `CASE`; los no incluidos se clasifican como `PARTICULAR`. |
| `ESTABLECIMIENTO_SAT` | `FACTURA PAGADA - PARQUEO` | `FACTURA CAMBIARIA` |
| Signo para `IdTipoDocumento = 3` | Conserva los importes originales. | Multiplica por -1 `SUBTOTAL` y `MONTO_SIN_IMPUESTO`. |

En ambas ramas se exige `FechaAnulacion IS NULL` y se excluye
`IdTipoDocumento = 5`. Las comparaciones de serie usan la intercalación
`SQL_Latin1_General_CP1_CI_AS`. Por la lógica SQL, valores NULL en
`SerieDocumento`, `SerieDte` o `IdTipoDocumento` no satisfacen esos filtros.
Las listas de NIT y valores literales están en el script 02; son reglas
codificadas, no una consulta a `DIM_CONVENIO`. Si cambian las reglas de
negocio, deben revisarse y aprobarse antes de cambiar el procedimiento.

## 6. Qué hace cada script

1. **01** usa `CREATE OR ALTER` para definir
   `dbo.usp_Crear_FACT_FEL_DETALLE`; ejecutar el archivo **no crea la tabla**.
   Al ejecutar después el procedimiento, comprueba que exista `DIM_FECHA` y
   crea la fact y su FK si la fact no existe. Si ya existe, informa y no
   modifica ni valida su estructura.
2. **02** define `dbo.usp_Cargar_FACT_FEL_DETALLE`, pero **no lo ejecuta**.
   El procedimiento registra una carga, prepara una instantánea de la
   fuente y sincroniza la fact completa como se explica en la sección 8.
3. **03** modifica datos al ejecutarse: agrega solo fechas faltantes del
   01/01/2018 al 31/12/2027 y valida la cobertura de ese intervalo en una
   transacción. `SK_FECHA` se forma como `AAAAMMDD`, la semana es ISO y los
   nuevos feriados se ponen en cero. No actualiza fechas existentes ni
   establece el calendario oficial de feriados. El rango no garantiza cubrir
   fechas FEL fuera de él.
4. **04** modifica la restricción `CK_ETL_CARGAS_ESTADO` para permitir
   `FACT_OK` sin cambiar las filas existentes. Exige que el CHECK esté
   habilitado, validado y tenga exactamente la definición esperada por el
   script. Si difiere, se detiene sin reemplazarlo. **No es repetible sin
   revisión**: una vez agregado `FACT_OK`, la definición ya no coincide con
   la esperada. Si el estado ya está permitido, verifíquelo y omita el script;
   ante cualquier otra diferencia, consulte al DBA.
5. **05** define, pero no ejecuta, `dbo.usp_CargarDimConvenio`. Toma convenios
   de `STG_ATENCIONES` para `ORACLE_MV`, elimina espacios de extremos y
   comprime espacios repetidos antes de comprobar conflictos. Si un código
   conserva nombres distintos, falla y revierte. Actualiza convenios
   existentes e inserta nuevos; código 3 es particular, los demás se marcan
   como seguro, y nombres con BUPA o PAN-AMERICAN se clasifican como
   internacionales. Es un ajuste complementario del flujo de atenciones:
   **no es requisito de la carga FEL ni relaciona FEL con DIM_CONVENIO**.
   Sustituye la definición previa del procedimiento al instalarlo, por lo que
   debe aprobarse por separado.

## 7. Preparación y orden sugerido

Primero probar en un ambiente no productivo, con respaldo y autorización.
Los archivos copiados son evidencia y scripts operativos: no ejecutarlos
automáticamente solo por estar en esta carpeta.

1. Verificar que existan `DW_HOSPITAL`, `DW_HOSPITAL_STAGING` y `FEL` en la
   misma instancia, con `dbo.DIM_FECHA` y `ctl.ETL_CARGAS` compatibles.
   Revisar permisos para leer `FEL.dbo.Dte`, `FEL.dbo.DteDetalle` y fecha,
   escribir la fact y control ETL, y crear o alterar los objetos pertinentes.
2. Confirmar con el DBA que `ALLOW_SNAPSHOT_ISOLATION` esté habilitado en
   `FEL` y `DW_HOSPITAL`. El procedimiento lo exige y **no lo habilita**;
   cambiar esta opción puede incrementar el uso de versionado.
3. Revisar la cobertura real de fechas de los documentos seleccionados.
   Si procede, ejecutar el script 03; ampliar por separado cualquier fecha
   necesaria fuera de 2018-2027. Validar los feriados antes de usarlos.
4. Verificar que `FACT_OK` esté permitido en el CHECK de control. Si no lo
   está, revisar y ejecutar el script 04 únicamente cuando su condición
   estricta sea aplicable.
5. Ejecutar el archivo 01 para definir el procedimiento y luego ejecutar
   `EXEC dbo.usp_Crear_FACT_FEL_DETALLE;` en `DW_HOSPITAL`. Si la fact ya
   existe, comprobar que coincide con la definición antes de cargar.
6. Ejecutar el archivo 02 para definir el procedimiento. Revisar filtros,
   integridad y alcance de la fuente, especialmente por las eliminaciones
   descritas abajo. Ejecutarlo en `DW_HOSPITAL`, sin transacción externa y
   con `IMPLICIT_TRANSACTIONS` desactivado:

   ```sql
   SET IMPLICIT_TRANSACTIONS OFF;
   EXEC dbo.usp_Cargar_FACT_FEL_DETALLE;
   ```

7. Revisar el resultado y el control ETL. El script 05 es opcional y tiene
   efectos independientes; solo instalarlo y ejecutar el procedimiento de
   convenio cuando corresponda al flujo de atenciones.

## 8. Sincronización, auditoría y errores

La carga inserta en `DW_HOSPITAL_STAGING.ctl.ETL_CARGAS` una entrada con
proceso `ETL_FACT_FEL`, origen `FEL` y tipo `SQLSERVER`. Después verifica la
fact, la fuente y el aislamiento; inicia una transacción `SNAPSHOT` y pide
un bloqueo exclusivo de aplicación sin espera para impedir dos cargas
simultáneas del mismo procedimiento.

La tabla temporal `#FUENTE` tiene clave primaria `ID_DETALLE`; un identificador
duplicado provoca error. Si no hay filas seleccionadas o falta alguna fecha en
`DIM_FECHA`, la carga falla antes de sincronizar. Después:

1. Actualiza las filas existentes que cambiaron, comparando todos los datos
   de negocio, incluidos textos en forma binaria.
2. Inserta los `ID_DETALLE` nuevos.
3. **Elimina de la fact todos los `ID_DETALLE` ausentes de la fuente
   seleccionada**, por ejemplo, los de documentos anulados o que ahora quedan
   fuera de los filtros. No es una carga solo incremental.
4. Actualiza el control a `FACT_OK` y confirma la fact y ese estado juntos.
   Devuelve identificador, fecha y cantidades de fuente, inserciones,
   actualizaciones y eliminaciones. El número eliminado también se guarda en
   `MENSAJE` del control.

La protección contra fuente vacía **no detecta una fuente incompleta pero no
vacía**. Un problema de origen, permisos o filtros que reduzca el conjunto
puede producir eliminaciones masivas: validar el alcance y contar las filas
antes de cada ejecución, especialmente en producción. No ejecutar si no se
puede confiar en que la fuente visible es el histórico completo esperado.

Ante un error dentro del proceso se revierte la transacción y se intenta
marcar la carga `ERROR`, propagando el error. Si también falla el registro de
error, se informa expresamente. Si el fallo ocurre antes de obtener
`ID_CARGA`, puede no existir registro de control. `FECHA_CARGA` usa
`GETDATE()` del servidor; `FECHA_FIN` de control usa `SYSUTCDATETIME()`.

## 9. Consultas de comprobación

Son consultas de lectura para ejecutar después de verificar las bases y
permisos. Comparar resultados con la fuente y con los conteos devueltos por
la ejecución; no implican por sí solas que las reglas de negocio sean correctas.

```sql
-- Control: últimas ejecuciones de FEL y su resultado.
SELECT TOP (20) ID_CARGA, ESTADO, FECHA_INICIO, FECHA_FIN,
       FILAS_LEIDAS, FILAS_VALIDAS, FILAS_INSERTADAS,
       FILAS_ACTUALIZADAS, MENSAJE
FROM DW_HOSPITAL_STAGING.ctl.ETL_CARGAS
WHERE COD_PROCESO = 'ETL_FACT_FEL'
ORDER BY ID_CARGA DESC;

-- Alcance y totales: no mezclar monedas.
SELECT ID_MONEDA, TIPO_FACTURA, COUNT_BIG(*) AS DETALLES,
       MIN(FECHA_DTE) AS PRIMERA_FECHA, MAX(FECHA_DTE) AS ULTIMA_FECHA,
       SUM(SUBTOTAL) AS SUBTOTAL, SUM(MONTO_SIN_IMPUESTO) AS SIN_IMPUESTO
FROM DW_HOSPITAL.dbo.FACT_FEL_DETALLE
GROUP BY ID_MONEDA, TIPO_FACTURA;

-- Debe devolver cero: fechas inexistentes o inconsistentes con la cabecera.
SELECT COUNT_BIG(*) AS FECHAS_INVALIDAS
FROM DW_HOSPITAL.dbo.FACT_FEL_DETALLE AS F
LEFT JOIN DW_HOSPITAL.dbo.DIM_FECHA AS D ON D.SK_FECHA = F.SK_FECHA_DTE
WHERE D.SK_FECHA IS NULL OR D.FECHA <> CONVERT(date, F.FECHA_DTE);

-- Estado de aislamiento requerido por la carga.
SELECT name, snapshot_isolation_state_desc
FROM sys.databases
WHERE name IN (N'FEL', N'DW_HOSPITAL');
```

Para una conciliación completa, contrastar los `ID_DETALLE`, filtros,
clasificaciones e importes de la fact con las dos ramas exactas del script
02 en una misma ventana de corte; también investigar diferencias de conteos
y documentos anulados. Las consultas anteriores son controles iniciales, no
sustituyen esa conciliación ni una prueba de carga.
