# Contexto para continuar la documentación hospitalaria

## 1. Objetivo del encargo

Continuar la página local de documentación del proyecto de data warehouse
hospitalario, SSIS, facturación electrónica FEL y Power BI. La documentación
debe explicar de dónde vienen los datos, cómo pasan por las etapas ETL, cómo
se organiza el modelo y cómo se usan en los informes.

El usuario quiere una presentación formal y estética con los colores de Centro
Médico. El texto descriptivo debe estar justificado y aprovechar el ancho
disponible; evitar fondos de color en palabras o rutas dentro del texto y
evitar resaltarlas en negrita. Mantener títulos y navegación legibles. El
pie debe indicar «Carlos Soto · Analista de Inteligencia de Datos» y
«Documentación técnica».

La decisión vigente es **uso local**, abriendo el sitio directamente en el
navegador, sin servidor ni servicios externos. No publicar información interna
ni crear o subir un repositorio sin una nueva autorización expresa y una
revisión de qué contenido puede compartirse. Las capturas, los datos de
modelo, SQL y paquetes pueden contener información sensible.

El usuario no ha indicado una lista cerrada de nuevas funcionalidades para
«terminar» la página. Empezar por revisar los pendientes concretos de este
documento y consultar con él si hace falta decidir alcance o cambiar el
comportamiento existente; no inventar requisitos ni presentar hipótesis como
hechos.

## 2. Estado actual del sitio

La raíz del proyecto es `C:\Users\csoto\Documents\DW_HOSPITAL_SQL`. Al momento
de preparar este documento no se identificó un repositorio Git en esa raíz.
El punto de entrada es `04_DOCUMENTACION\index.html`.

Los HTML en `04_DOCUMENTACION` son archivos generados:

| Archivo | Función |
|---|---|
| `index.html` | Inicio y arquitectura general. |
| `modelo.html` | Modelo estrella interactivo. |
| `informes.html` | Capturas de los dos informes Power BI. |
| `proyecto.html` | Guía general del proyecto. |
| `fel.html` | Guía específica de `FACT_FEL_DETALLE`. |
| `visor.html` | Vista del contenido de archivos enlazados. |

Las fuentes del sitio están en `04_DOCUMENTACION\sitio`:

- `plantilla.html`: estructura común, navegación y pie de página.
- `plantilla-documento.html`: plantilla de las guías generadas por Pandoc.
- `inicio.html`, `modelo.html`, `informes.html` y `visor.html`: módulos de
  contenido de cada vista.
- `estilos.css`: presentación adaptable, incluidas reglas de las guías y el
  visor. La justificación de los párrafos y listas de las guías no limita su
  ancho a 95 caracteres.
- `modelo-interactivo.js`: visor SVG local de tablas, campos y relaciones,
  con selección, teclado, zoom, restablecimiento y arrastre.
- `visor.js`: muestra los archivos de texto enlazados. Para SQL utiliza
  resaltado generado por Pandoc con una apariencia oscura similar a un
  editor; los demás archivos se muestran como texto.
- `generar.cjs`: lee las fuentes, invoca Pandoc y genera las páginas, además
  de `modelo-datos.js` y `archivos-datos.js`. Estos dos JavaScript son
  generados, no son la fuente principal para editar.

Las guías Markdown son `README_PROYECTO_DW_SSIS_POWER_BI.md` y
`README_FACT_FEL_DETALLE.md`, en `04_DOCUMENTACION`. Cambiar las guías o los
módulos y regenerar, en lugar de editar únicamente los HTML generados.

Desde PowerShell, situado en `04_DOCUMENTACION`, con Node.js y Pandoc
instalados:

```powershell
node sitio\generar.cjs
```

Regenerar también cuando cambien el DBML o los archivos de texto enlazados:
el visor utiliza una copia generada de su contenido y no lee los cambios en
tiempo real. El generador necesita que las rutas enlazadas existan; algunas
están fuera del proyecto, como los paquetes SSIS y el SQL de ventas.
`archivos-datos.js` incluye el contenido completo de los archivos enlazados,
incluidos paquetes SSIS; tratarlo como información interna, revisar qué
contiene antes de compartirlo y no exponer credenciales ni datos personales.
Los enlaces a PBIX y carpetas no son archivos de texto del visor.

En la última revisión se generaron seis páginas, ocho tablas y siete
relaciones del DBML, y 38 archivos para el visor. Se probaron localmente
selección del diagrama, teclado, zoom, arrastre, navegación, capturas,
visualización de SQL y SSIS, y diseño móvil. Es una comprobación del estado
de ese momento, no una garantía de que cambios posteriores sigan funcionando.

## 3. Fuentes: dónde buscar y para qué

Primero leer ambas guías: recogen la descripción detallada, las fuentes y
limitaciones que ya se identificaron. Después contrastar cada dato con su
fuente original; documentar la ruta y la fecha de cualquier nueva revisión.
Las rutas externas siguientes existen en este equipo, pero no forman parte
de la carpeta `DW_HOSPITAL_SQL` y podrían no existir en otro equipo.

| Fuente | Qué aporta |
|---|---|
| `01_STAGING\DW_HOSPITAL_STAGING_SQLServer2019.sql` | Control ETL, landing RAW, staging, validaciones y vistas. |
| `02_DW\01_DW_HOSPITAL_ESTRUCTURA.sql` y `02_DW\02_DW_HOSPITAL_CARGAR_DIMENSIONES_DESDE_STG.sql` | Estructura DW y alternativa de carga conjunta de dimensiones. |
| `03_OPERACION\01_EJECUTAR_CARGA_FACT_ATENCIONES.sql` y `03_OPERACION\02_VALIDAR_ESTADO_DW.sql` | Invocación de la fact de atenciones y controles iniciales del DW. |
| `SP_SQL` | Consulta Oracle, procedimientos de dimensiones, procedimiento `dbo.usp_CargarFactAtenciones` y scripts de actualización. Localizar el archivo de la fact por nombre en la carpeta: contiene un carácter invisible antes de `dbo`. |
| Scripts `DIM_*.sql` y `FACT_ATENCIONES.sql` en la raíz | Definiciones y alternativas individuales; no asumir que deban ejecutarse todas. |
| `04_DOCUMENTACION\DW_HOSPITAL_DDL` | Cinco SQL FEL copiados de `C:\Users\csoto\Documents\EquipoHCM\sql\DW_HOSPITAL_DDL`: creación, carga, fechas, control ETL y ajuste opcional de convenio. |
| `04_DOCUMENTACION\Diseno_Modelo_Estrella_Hospital_FEL.dbml` | Tablas, campos, notas y relaciones usados por el diagrama interactivo. |
| `04_DOCUMENTACION\Diseno_Modelo_Estrella_Hospital_FEL.dbdiagram` | Configuración visual original; fue modificada por el usuario. No sobrescribirla. |
| `04_DOCUMENTACION\Flujo_Maestro_SSIS.png` | Captura del diseño del maestro, no evidencia de ejecución exitosa. |
| `04_DOCUMENTACION\POWER_BI\Medidas_Cubo_Seguros.dax.txt` y `Consultas_Cubo_Seguros_PowerQuery.m.txt` | Referencias recibidas con 45 medidas DAX y seis consultas M para el cubo. El PBIX vigente consulta la base limpia y presenta resultados con DAX; el modelo revisado identifica vistas `pbi.vw_*` de `DW_HOSPITAL`. El bloque M que parte de CSV es una receta alternativa, no el origen vigente. |
| `C:\Users\csoto\source\repos\ETL_VentasHospitalDWCopiaSecured` | Proyecto Visual Studio y paquetes `.dtsx` guardados: maestro, carga Oracle, alternativa CSV, fact de atenciones y fact FEL. También contiene un paquete de réplica Oracle; confirmar su uso real antes de atribuirlo al maestro. |
| `C:\Users\csoto\Documents\Cubo\Cubo_Seguros_HospitalUpgrade.pbix` y `C:\Users\csoto\Documents\Cubo\Documentacion_Proceso_Cubo_Hospitalario.md` | Informe del cubo y su historia. Revisar el PBIX o el modelo abierto para confirmar medidas, relaciones y versiones; la documentación histórica no certifica resultados actuales. |
| `C:\Users\csoto\Documents\Estadisticas por ventas de atencion\VentasAtencion_Dinamico.pbix`, `VentasAtencion_Dinamico.pbip` y `VentasAtencion_Dinamico.sql` | Informe de ventas dinámico, proyecto y consulta de origen. Sus carpetas `VentasAtencion_Dinamico.SemanticModel` y `VentasAtencion_Dinamico.Report` incluyen `model.bim` y `report.json` para revisar metadatos guardados. |
| `04_DOCUMENTACION\img` | Diagrama PNG y ocho capturas: seis del cubo de seguros y dos del informe de ventas dinámico. Son imágenes de un momento, no datos en vivo. |
| `LEEME.txt` | Indicaciones de la entrega inicial y regeneración de la página. Algunas limitaciones históricas ya fueron superadas; contrastarlas con la guía general y los archivos reales. |

Las conversaciones anteriores son contexto complementario, no una fuente
definitiva del estado instalado. Consultarlas solo si están disponibles y
contrastar sus afirmaciones con los archivos, el entorno y los responsables.

## 4. Hechos importantes para no confundir

- Atenciones: Oracle MV alimenta SSIS, RAW/STG, dimensiones y
  `FACT_ATENCIONES`; el maestro guardado usa el paquete Oracle. CSV es una
  alternativa, no el hijo observado en ese maestro.
- FEL: la carga usa `FEL.dbo.Dte` y `FEL.dbo.DteDetalle`, registra control
  ETL y sincroniza `FACT_FEL_DETALLE`. No pasa por `STG_ATENCIONES`. La carga
  puede eliminar filas ausentes de la fuente filtrada; no ejecutarla a ciegas.
- Ambas facts tienen granos distintos. En el diseño FEL comparte `DIM_FECHA`
  con atenciones, pero no hay una relación directa entre facts ni una FK de
  FEL a convenio. No unirlas o sumar importes como si fueran equivalentes.
- El DBML es conceptual. Por ejemplo, muestra `ES_FIN_DE_SEMANA`, mientras
  que los scripts físicos usan `ES_FIN_SEMANA`. `sysdiagrams` es metadato de
  SQL Server, no una dimensión analítica. Contrastar con SQL y base instalada.
- En la revisión anterior, el cubo importaba vistas del DW y el informe de
  ventas consultaba la réplica `ORACLE_DBAMV`, no las facts del DW. No se
  observó FEL como tabla de hechos en los dos modelos abiertos. Revisar de
  nuevo antes de afirmar que esto sigue vigente.
- Los dos informes y sus capturas no demuestran que los KPI sean actuales,
  estén conciliados o aprobados. No presentar datos de ejemplo como resultados
  en vivo.

## 5. Qué falta en la documentación y de dónde obtenerlo

Los puntos siguientes son validaciones pendientes, no funcionalidades cuya
ausencia se haya comprobado en el entorno de producción. La guía general,
sección 11, y la guía FEL contienen más detalle.

1. **Despliegue y configuración de SSIS.** Ya se consultaron SQL Agent y
   SSISDB en modo de solo lectura el 07/12/2026. El proyecto desplegado
   `ETL_VentasHospitalDW` ejecutó `ETL_00_MAESTRO.dtsx` correctamente ese día;
   del 01/12 al 07/12 hubo 9 ejecuciones exitosas y 12 fallidas, con la última
   falla el 04/12 a las 12:00. La carga separada `ETL_OracleDBAMV` tuvo 5 de 5
   ejecuciones exitosas y la más reciente fue el 07/12. El maestro desplegado
   no incluyó la rama FEL y no se encontró job/ejecución FEL en esos
   historiales. La fuente local examinada es `ETL_VentasHospitalDWCopiaSecured`;
   comparar sus paquetes, parámetros, configuración y permisos con el proyecto
   desplegado antes de considerarlos la misma versión.
2. **Versiones instaladas.** Comparar los procedimientos de `SP_SQL`,
   `DW_HOSPITAL_DDL` y las alternativas de dimensión contra las definiciones
   de la instancia SQL Server. Registrar entorno, fecha y diferencias sin
   divulgar credenciales. Definir con el DBA cuál versión está vigente.
3. **Conciliación de extracción Oracle.** Revisar la sección 5.1 de la guía
   general y `SP_SQL\SELECT S1.CD_ATENDIMENTO, S1.sql`. En la rama de remesas
   del `UNION ALL` hay una correspondencia de posiciones de importes que
   debe contrastarse con Finanzas mediante casos de atención individual y
   remesa, a la misma fecha de corte. Acordar también la ventana de
   actualización de registros antiguos. No declarar un error financiero
   confirmado sin esa conciliación.
4. **Completitud y calidad de atenciones.** Comparar RAW, STG, dimensiones y
   fact por lote; revisar rechazos, filas sin dimensiones, atenciones sin
   fact y altas sin fecha correspondiente. Partir de los controles de la
   sección 10 de la guía y `03_OPERACION`, complementándolos con evidencia
   de ejecución autorizada.
5. **Conciliación y operación FEL.** La tabla y el procedimiento de carga
   están presentes, pero no se encontró job ni ejecución de paquete FEL en
   Agent/SSISDB consultados el 07/12/2026. Falta confirmar si la carga se
   ejecuta por otra vía. Antes de programarla o ejecutarla, contrastar
   `ID_DETALLE`, filtros, importes y clasificaciones contra la fuente FEL en
   la misma ventana de corte; revisar fechas, moneda, anulaciones,
   inserciones, actualizaciones y eliminaciones. La protección de fuente vacía
   no detecta una fuente incompleta pero no vacía. Consultar la guía FEL,
   secciones 5, 8 y 9, y coordinar con el DBA.
6. **KPI, actualización y seguridad Power BI.** Comparar modelos abiertos,
   guardados y publicados; documentar fórmulas completas, grano, filtros,
   moneda, última actualización, permisos y validación de negocio. Contrastar
   las 45 medidas DAX de `POWER_BI` con el modelo publicado y registrar el
   texto exacto de la consulta/vistas que accede a `DW_HOSPITAL`. El bloque
   Power Query CSV es una receta alternativa. Revisar también el PBIP/modelo
   y SQL de ventas, y la réplica `ORACLE_DBAMV` con sus responsables. Los
   informes tienen orígenes y filtros distintos.
7. **Reglas operativas.** Confirmar calendario oficial de feriados, criterios
   de horas pico y precisión de duración con negocio. Los scripts de fechas
   ponen feriado en cero para fechas nuevas; no representan automáticamente
   el calendario oficial.
8. **Capturas y trazabilidad visual.** Ya se agregó
   `img\Calidad de datos.png` para la página «Calidad de
   Datos» del cubo y se incluyó en la galería local. La imagen indica que es
   solo para el equipo de datos y Finanzas y que no debe publicarse. Revisar
   sensibilidad antes de compartirla o publicar el sitio. No fabricar
   imágenes o cifras.
9. **Actualización de documentación histórica.** `LEEME.txt` conserva
   afirmaciones de la entrega anterior que ya no reflejan todos los archivos
   encontrados, como la ausencia de paquetes y de la definición local de la
   fact. Acordar si conviene actualizar esas secciones, preservando la
   distinción entre archivos locales y objetos instalados.

Para cada validación, registrar fuente, fecha, entorno, resultado y responsable
cuando estén disponibles; marcar como pendiente lo que no se pueda verificar.
No ejecutar cargas, alterar bases ni acceder a entornos productivos sin
autorización explícita. Evitar copiar información sensible a nuevos archivos.

## 6. Validación recomendada al continuar

1. Regenerar y abrir `index.html` directamente en el navegador; probar las
   seis páginas y sus enlaces, índices y capturas sin servidor.
2. Verificar texto justificado y ancho tanto en escritorio como en móvil,
   sin desbordamiento de la página; conservar el desplazamiento horizontal
   de código o tablas cuando sea necesario.
3. Comprobar el diagrama desde el DBML: selección con ratón y teclado,
   campos, notas, relaciones, zoom, restablecimiento y arrastre. No atribuir
   relaciones que no estén en la fuente.
4. Abrir desde ambas guías un SQL y un archivo no SQL; confirmar que el
   contenido coincida con el original, que el resaltado no modifique el código
   y que se informe un archivo no disponible.
5. Revisar que no se expongan secretos ni datos personales en las páginas,
   capturas o archivos generados. No ejecutar SQL ni paquetes durante las
   pruebas visuales.
