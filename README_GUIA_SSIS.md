# Guía práctica de SSIS para el proyecto hospitalario

Referencia para que otro programador pueda orientarse en la solución,
entender los paquetes y construir flujos compatibles con el proceso existente.
Los nombres y ejemplos concretos se basan en el proyecto `ETL_VentasHospitalDW`
que estaba abierto en Visual Studio al preparar esta guía. La captura del
maestro corresponde a la imagen del proyecto que ya acompaña esta documentación;
la vista del flujo de datos también se inspeccionó en la sesión abierta.

> **Separación importante:** esta guía describe el proyecto local observado y
> el patrón técnico. No afirma que todos los paquetes de la copia local sean
> los mismos artefactos publicados en SSISDB. Antes de hacer cambios o ejecutar
> procesos, comparar el paquete, sus parámetros y las conexiones desplegadas.

## 1. Qué contiene un proyecto de Integration Services

En Visual Studio, una solución SSIS organiza los paquetes y recursos del
proyecto. En el proyecto abierto se identificó el destino **SQL Server 2019**,
un archivo `Project.params`, administradores de conexiones compartidos y estos
paquetes:

| Paquete observado | Responsabilidad descrita por el nombre y el flujo |
|---|---|
| `ETL_00_MAESTRO.dtsx` | Orquesta los paquetes y las cargas de dimensiones/hechos. |
| `ETL_01_ATENCIONES_CSV.dtsx` | Ruta alternativa de entrada desde archivo CSV. |
| `ETL_01_ATENCIONES_ORACLE.dtsx` | Extrae atenciones desde Oracle y las envía a RAW/STG. |
| `ETL_02_CARGAR_FACT_ATENCIONES.dtsx` | Ejecuta la carga del hecho de atenciones. |
| `ETL_03_CARGAR_FACT_FEL.dtsx` | Carga de detalle FEL en la copia local. Su automatización en el maestro desplegado no está confirmada. |
| `ETL_03_CARGAR_ORACLE_DBAMV.dtsx` | Paquete separado para actualizar la réplica Oracle en SQL Server. |

Un archivo **`.dtsx`** es un paquete. Contiene su flujo de control, flujos de
datos, variables, parámetros, eventos y, según el alcance elegido,
administradores de conexiones. El proyecto agrupa y comparte esos recursos;
al compilar con el modelo de implementación de proyecto se genera un archivo
**`.ispac`** para desplegar el conjunto en SSISDB.

En el diseñador del paquete se usan estas superficies:

- **Flujo de control:** ordena tareas y define qué ocurre ante éxito, error,
  finalización o una expresión.
- **Flujo de datos:** mueve filas desde orígenes, pasa por transformaciones y
  termina en destinos. Es un pipeline que SSIS procesa en búferes.
- **Parámetros y variables:** permiten separar valores de configuración,
  entradas del paquete y estado temporal de ejecución.
- **Controladores de eventos:** permiten responder a sucesos como `OnError` o
  `OnTaskFailed` sin repetir la misma lógica en cada tarea.
- **Administradores de conexiones:** definen cómo conectarse a una fuente o
  destino; no son las tareas que realizan la lectura o escritura.

## 2. Cómo leer el maestro del proyecto

La captura del flujo maestro muestra la ruta principal de atenciones y una
rama FEL conectada después de la dimensión de fecha:

![Captura del flujo de control del maestro SSIS abierto en Visual Studio](Flujo_Maestro_SSIS.png)

En el diagrama local, las flechas verdes representan restricciones de
precedencia por éxito. El recorrido visible puede leerse así:

![Diagrama visual del flujo maestro SSIS](sitio/ssis-maestro.svg)

La rama FEL y la continuación de atenciones son dependencias distintas que
parten de la dimensión de fecha. Si las condiciones de precedencia se cumplen
y hay concurrencia disponible, SSIS puede ejecutarlas en paralelo; no se debe
interpretar el dibujo como una secuencia lineal entre ambas ramas. La copia
local muestra esa relación; no prueba que FEL forme parte del maestro
desplegado que se consultó.

El diagrama es una ilustración vectorial con animación sutil al recorrer las
conexiones. Cada caja representa un paquete o una tarea de carga; el color
verde de las conexiones indica que la siguiente tarea depende del éxito de la
anterior.

Al seleccionar una tarea en el diseñador se pueden revisar sus propiedades,
su editor y sus conexiones. Conviene asignar nombres explícitos, por ejemplo
`EJECUTAR_ETL_01_ATENCIONES`, `SQL_INICIAR_CARGA_ORACLE` y
`DFT_EXTRAER_ATENCIONES_ORACLE`, en vez de dejar nombres como `Task 1`.

## 3. Flujo de control: tareas y precedencia

### Ejecutar SQL

La tarea **Ejecutar SQL (Execute SQL Task)** ejecuta una instrucción o un
procedimiento mediante un administrador de conexiones. Es adecuada para
iniciar una carga, procesar STG, registrar un error, actualizar estado o llamar
un procedimiento de carga.

Propiedades habituales:

| Propiedad | Para qué sirve |
|---|---|
| `ConnectionType` / `Connection` | Selecciona el proveedor y el administrador de conexiones. |
| `SQLSourceType` / `SQLStatement` | Indica si el SQL está escrito en la tarea, en un archivo o en una variable. |
| `ResultSet` | Define si no hay resultados, se devuelve una fila, un conjunto completo o XML. |
| `Parameter Mapping` | Asocia parámetros de entrada/salida con variables SSIS y su tipo. |
| `Result Set` | Mapea columnas devueltas por la consulta a variables SSIS. |
| `TimeOut` y `BypassPrepare` | Ajustes de ejecución/preparación del comando según proveedor y consulta. |

En la tarea `SQL_PROCESAR_ATENCIONES_STG` revisada, el ejemplo visible ejecuta
directamente el procedimiento almacenado:

```sql
EXEC stg.usp_ProcesarAtencionesDesdeRaw;
```

La configuración observada usa el administrador OLE DB del proyecto, SQL
escrito directamente en la tarea, `ResultSet = None` y
`BypassPrepare = True`. La captura revisada no mostraba un mapeo de parámetros;
no se debe asumir que el procedimiento recibe variables SSIS. Si una tarea sí
necesita parámetros, configurar su dirección, tipo y mapeo en **Parameter
Mapping**. Con OLE DB suelen ser posicionales (`?`); confirmar el orden que
requiere el proveedor y no concatenar valores externos al SQL.

En el flujo local de atenciones se observó una tarea SQL para iniciar el lote,
una tarea de flujo de datos, otra tarea SQL para procesar STG y una ruta de
error que marca la carga como fallida. Antes de considerar la tarea terminada,
verificar que el estado y los conteos de control se actualicen también en los
caminos de error.

### Otras tareas y contenedores

La caja de herramientas de SSIS incluye tareas de uso común como **Flujo de
datos**, **Ejecutar paquete**, **Script**, **Sistema de archivos**,
**Inserción masiva**, **Enviar correo**, **Ejecutar proceso** y
**Generación de perfiles de datos**. También hay tareas especializadas para
Analysis Services, FTP, XML, Azure y mantenimiento. Que una tarea aparezca en
la caja de herramientas no significa que se utilice en este proyecto.

Los contenedores más usados son:

- **Contenedor de secuencias:** agrupa tareas que comparten alcance, eventos,
  variables o configuración transaccional.
- **Foreach Loop:** repite tareas sobre una colección; por ejemplo, archivos
  de una carpeta o filas de un enumerador.
- **For Loop:** repite mientras una expresión de inicialización/evaluación/
  incremento lo permita.

Las restricciones de precedencia conectan tareas y tienen una condición:

- **Success:** continuar si la tarea terminó correctamente (verde).
- **Failure:** continuar por la ruta de error (rojo).
- **Completion:** continuar tanto si terminó bien como si falló (azul).
- **Expression:** evaluar una expresión, sola o combinada con un resultado.

Usar una ruta de error explícita para registrar paquete, tarea, lote y mensaje.
Evitar conectar una ruta `Completion` a una carga posterior sin comprobar
también el resultado, porque podría hacer que continúe después de un fallo.

![Esquema de las opciones de configuracion de precedencia, Execute SQL y conexiones](sitio/ssis-configuracion.svg)

La ilustración es un esquema didáctico, no una captura literal ni una copia de
los valores guardados en cada línea. Para revisar una conexión, abrir su
administrador desde la parte inferior del diseñador o desde **Administradores
de conexiones** del proyecto. Para revisar una precedencia, abrir el menú
contextual de la línea y elegir **Editar**. En el editor:

1. **Evaluation operation** permite elegir `Constraint`, `Expression`,
   `Expression and Constraint` o `Expression or Constraint`.
2. **Value** define el resultado esperado de la tarea anterior: `Success`,
   `Failure` o `Completion`. El color de la línea se actualiza según ese valor.
3. **Expression** se completa solo cuando se necesita una condición adicional;
   su resultado debe ser booleano.
4. **Multiple constraints** define cómo se combinan varias líneas que llegan a
   la misma tarea. `Logical AND` exige que todas se cumplan; `Logical OR`
   permite continuar cuando se cumple al menos una.

Para configurar una ruta de error, selecciona `Failure` y conecta la línea a
la tarea que registra el fallo. La tarea de error debe preservar y reportar la
falla original; no debe convertir silenciosamente una carga fallida en exitosa.

## 4. Flujo de datos: componentes observados y disponibles

En el paquete local `ETL_01_ATENCIONES_ORACLE`, el flujo de datos abierto en
Visual Studio muestra esta ruta:

![Diagrama del flujo de datos de Oracle a RAW](sitio/ssis-dataflow-oracle.svg)

El origen Oracle, el componente de script y el destino RAW estaban validados
en el diseñador. Esto describe la copia local inspeccionada, no necesariamente
la versión instalada en SSISDB.

### Componentes de esta ruta

| Componente | Función y configuración a revisar |
|---|---|
| **Origen Oracle** (`SRC_ORACLE_ATENCIONES`) | Consulta Oracle usando el administrador de conexiones Oracle. Elegir la consulta o tabla/vista, comprobar columnas y tipos que entrega el proveedor y limitar la lectura con filtros del origen cuando corresponda. |
| **Componente de script** | Permite lógica .NET por fila o por búfer cuando las transformaciones nativas no bastan. Definir entradas/salidas, columnas y modo de sincronía; documentar qué modifica y qué conserva. Para operaciones sencillas preferir columnas derivadas, conversiones o búsquedas nativas. |
| **Destino SQL Server** (`DST_RAW_ATENCIONES`) | Escribe filas en SQL Server. Mapear cada columna de entrada a su columna de destino y validar tipos, longitudes y nulabilidad. Configurar el modo de carga tras medirlo en el entorno de prueba. |

### Otros componentes habituales

| Grupo | Componentes que pueden aparecer | Uso |
|---|---|---|
| Orígenes | OLE DB, ADO.NET, ODBC, archivo plano, Excel, XML, Oracle/CDC | Leer filas desde bases de datos, ficheros o proveedores instalados. |
| Transformación de columnas | **Derived Column**, **Data Conversion**, **Script Component** | Calcular una expresión, convertir tipo o ejecutar lógica personalizada. |
| Filtrado y combinación | **Conditional Split**, **Lookup**, **Merge Join**, **Union All**, **Merge** | Separar filas, buscar correspondencias o combinar conjuntos de filas. Revisar ordenación y claves requeridas por cada componente. |
| Agregación y flujo | **Aggregate**, **Sort**, **Multicast**, **Row Count** | Agrupar, ordenar, duplicar una salida o guardar el número de filas procesadas. `Sort` puede consumir memoria; usar ordenamiento en origen si conviene. |
| Destinos | OLE DB, ADO.NET, ODBC, archivo plano, Excel, destino sin formato | Escribir en tablas, archivos o formatos de intercambio. |

No añadir transformaciones por comodidad si el motor origen o SQL Server puede
hacerlas de forma más simple y medible. Evitar ordenar grandes volúmenes en el
pipeline sin necesidad, y validar que un `Lookup` no multiplique filas por una
clave duplicada.

### Errores de filas frente a errores de paquete

En los componentes que ofrecen **Error Output**, configurar conscientemente
qué hacer con errores de conversión o truncamiento: fallar el componente,
ignorar el error o redirigir la fila a una salida de rechazos. Para procesos
auditables, suele ser preferible redirigirla a una tabla de errores con lote,
número de fila, columna, valor y mensaje, y actualizar el conteo del lote.
Revisar tanto filas rechazadas como errores que sí detienen el paquete.

## 5. Administradores de conexiones y configuración

En el diseñador se observan administradores para Oracle y SQL Server; también
se ven conexiones compartidas en el proyecto. La solución muestra `Project.params`.
Usar estos conceptos para separar la lógica del paquete de los valores por
ambiente:

1. **Elegir el alcance.** Un administrador de conexiones de proyecto se
   comparte entre paquetes; uno de paquete queda limitado a ese `.dtsx`.
   Compartir la conexión cuando varios paquetes deban usar los mismos valores
   y proveedor.
2. **Crear/editar el administrador.** Seleccionar el proveedor que requiere
   el componente instalado. Configurar servidor o servicio, base/esquema
   cuando aplique, autenticación y propiedades específicas del driver. El
   proveedor Oracle debe estar instalado tanto en diseño como en el host que
   ejecuta SSIS; la arquitectura (32/64 bits) también debe ser compatible.
3. **Probar la conexión.** Verificarla desde el diseñador con una cuenta de
   mínimo privilegio y desde el host/identidad que ejecutará el paquete. Que
   funcione bajo la sesión del desarrollador no demuestra que funcionará en
   SQL Server Agent o SSISDB.
4. **Parametrizar diferencias.** Usar parámetros de proyecto/paquete y
   expresiones del administrador para valores que cambian entre desarrollo,
   prueba y producción. No mantener una ruta local del desarrollador como
   ruta de producción.
5. **Configurar valores al desplegar.** Desplegar el proyecto, crear o elegir
   un entorno SSISDB, asignar variables de ambiente a parámetros y validar la
   referencia del entorno. Mantener separados los valores por ambiente.

**Seguridad:** no guardar contraseñas en archivos `.dtsx`, capturas,
documentación, repositorio ni parámetros sin protección. No copiar
connection strings reales en ejemplos. En producción, utilizar el mecanismo
de secretos aprobado por el equipo y la identidad de ejecución correspondiente.
Revisar `ProtectionLevel` y evitar depender de una clave personal del
desarrollador; cifrar el paquete no sustituye la configuración de secretos
para el servidor.

En el administrador SQL que se revisó se observan el proveedor **Microsoft
OLE DB Driver for SQL Server**, autenticación de SQL Server y el catálogo
`DW_HOSPITAL_STAGING`. El servidor y el nombre de usuario se sustituyen por
marcadores en la ilustración y no se publican aquí. No se debe inferir ni
reproducir la contraseña a partir de una captura.

## 6. Variables, parámetros, expresiones y ámbito

- **Variables de paquete:** valores temporales o estado durante una ejecución,
  como `ID_CARGA`, conteos, banderas o mensajes. Una variable tiene ámbito:
  paquete, contenedor o tarea; usar el ámbito más estrecho que permita
  compartirla.
- **Parámetros de paquete:** valores de entrada a una ejecución, como una
  fecha inicial, modo de ejecución o ubicación parametrizada. Se asignan al
  ejecutar/desplegar.
- **Parámetros de proyecto:** valores compartidos por paquetes del proyecto;
  el `Project.params` del proyecto observado permite centralizar configuración.
- **Expresiones:** permiten construir propiedades en tiempo de ejecución a
  partir de variables/parámetros, por ejemplo una ruta de archivo o un nombre
  de tabla. Validar el valor final y escapar correctamente los datos.

Mantener consistentes los nombres de variables, parámetros, columnas de
resultado y parámetros SQL. Si una tarea SQL devuelve `ID_CARGA`, definir el
tipo numérico y mapear la columna de salida a la variable indicada; no suponer
que el resultado queda asignado automáticamente.

## 7. Patrón de carga de atenciones del proyecto

El flujo de control del paquete Oracle inspeccionado en Visual Studio muestra
las dos salidas del flujo de datos: procesar STG cuando termina correctamente
y marcar el lote con error si la extracción falla.

![Flujo de control del paquete de extraccion Oracle](sitio/ssis-control-oracle.svg)

Dentro de `DFT_EXTRAER_ATENCIONES_ORACLE` se ejecuta el pipeline visualizado en
la sección anterior: origen Oracle, componente de script y destino
`landing.RAW_ATENCIONES`.

El patrón completo es:

1. Iniciar un registro en `DW_HOSPITAL_STAGING.ctl.ETL_CARGAS` y guardar el
   identificador de lote en una variable SSIS.
2. Leer el resultado Oracle y llevar las filas a `landing.RAW_ATENCIONES`,
   conservando relación con `ID_CARGA` y `NUMERO_FILA`.
3. Tras el éxito del flujo, invocar `stg.usp_ProcesarAtencionesDesdeRaw` para
   tipar, validar, registrar errores y actualizar `stg.STG_ATENCIONES`.
4. Ante fallo de extracción, registrar el error del proceso sin marcar la
   carga como exitosa. Validar que el error handler no oculte el error
   original ni permita que el maestro continúe como si hubiera terminado bien.
5. En el maestro, cargar dimensiones antes del hecho para que este pueda
   resolver las claves sustitutas. Revisar la precedencia entre cada paquete
   y confirmar que las dependencias representan el orden que requiere el DW.

La extracción Oracle documentada usa una ventana móvil de 30 días. Una carga
correcta no significa que se haya releído todo el histórico ni que los datos
del DW hayan sido conciliados con la fuente.

## 8. Diseñar, ejecutar y depurar con seguridad

### Desarrollo

- Abrir la solución y comprobar el destino de SQL Server y los administradores
  de conexiones antes de editar paquetes.
- Guardar SQL de transformación/carga en scripts versionados cuando sea una
  rutina reutilizable; evitar dispersar SQL largo en muchas tareas.
- Dar nombres descriptivos a paquetes, tareas, conexiones, variables y
  parámetros. Documentar la intención en `Description`.
- Validar metadatos de origen y destino, especialmente columnas nuevas,
  precisión/escala decimal, longitudes de texto y fechas.
- Diseñar entradas pequeñas o de prueba para depurar transformaciones. No
  lanzar pruebas contra producción sin autorización y ventana acordada.

### Ejecución y diagnóstico

- Ejecutar primero el paquete de forma controlada desde Visual Studio o
  SSISDB, con una configuración de prueba.
- En el diseñador, revisar el progreso de tareas y filas por componente en la
  pestaña de flujo de datos; habilitar logging para errores y eventos
  relevantes.
- Revisar el mensaje del error, la tarea/componente donde ocurrió, conexión,
  mapeos y resultado devuelto. Corregir la causa, no limitarse a incrementar
  `MaximumErrorCount` o ignorar los errores.
- En SSISDB, revisar el estado de la ejecución, mensajes, duración, parámetros
  efectivos y valores de ambiente sin exponer secretos en capturas o logs.
- Comparar conteos entre origen, RAW, STG, dimensiones y fact; incluir filas
  rechazadas, duplicadas y no conciliadas.
- Mantener la salida de éxito de la tarea en coherencia con el estado del lote
  de control y propagar los fallos necesarios al paquete maestro.

### Despliegue de proyecto

En el modelo de despliegue de proyecto, se compila el proyecto SSIS para
generar `.ispac`; luego se despliega a una carpeta/proyecto de SSISDB. Después
se configuran parámetros, referencias de entorno y valores protegidos en el
servidor, y se valida una ejecución controlada. Si SQL Server Agent invoca el
paquete, confirmar proxy/identidad, proveedor Oracle instalado y modo de 32/64
bits en el host. La publicación del paquete y la actualización de Power BI
son operaciones separadas.

## 9. Lista rápida antes de entregar un paquete

- [ ] Nombres, descripciones, parámetros y conexiones son claros.
- [ ] Los valores de ambiente no dependen de rutas ni credenciales personales.
- [ ] El proveedor de Oracle/SQL está disponible en el host de ejecución.
- [ ] Las restricciones de precedencia cubren éxito y error correctamente.
- [ ] El SQL devuelve el conjunto esperado y sus parámetros/resultados están mapeados.
- [ ] El flujo valida tipos, tamaños, nulos, duplicados y claves de búsqueda.
- [ ] Los errores de fila son visibles y se contabilizan.
- [ ] Los conteos de filas permiten conciliar las etapas.
- [ ] Se probó con datos de prueba y configuración del ambiente de destino.
- [ ] Se comprobó el artefacto publicado, no solo el paquete local.
- [ ] La ejecución de ETL y la actualización de Power BI se verifican por separado.

## 10. Glosario breve

| Término | Significado |
|---|---|
| Control Flow | Grafo de tareas, contenedores y precedencias de un paquete. |
| Data Flow | Pipeline de filas que conecta orígenes, transformaciones y destinos. |
| Connection Manager | Configuración reutilizable para acceder a una fuente o destino. |
| Precedence Constraint | Condición que determina cuándo puede empezar una tarea siguiente. |
| `ID_CARGA` | Identificador de auditoría que relaciona filas y resultados con una ejecución ETL. |
| `.dtsx` | Archivo de paquete SSIS. |
| `.ispac` | Artefacto de despliegue de un proyecto SSIS. |
| SSISDB | Catálogo de Integration Services donde se despliegan, configuran y monitorean proyectos. |
| Environment reference | Asociación entre un proyecto SSISDB y un entorno de configuración. |
