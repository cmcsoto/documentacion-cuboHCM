# Acceso local al sitio

Abre `index.html` directamente en el navegador, con JavaScript y el
almacenamiento habilitados. El sitio está pensado para uso local y no requiere
servidor ni servicios externos. La cuenta inicial es `admin` y su contraseña
inicial es `admin502`. En el primer acceso se solicita cambiarla; la nueva
contraseña debe tener al menos ocho caracteres y ser diferente de la inicial.
El acceso necesita que el navegador permita `crypto.subtle` en el contexto
local; si el navegador lo bloquea al abrir el archivo, este mecanismo de
acceso no funcionará en ese navegador.

La contraseña nueva no se guarda en texto plano ni de forma reversible: se
almacena un verificador PBKDF2-SHA-256 con sal aleatoria en `localStorage`.
La sesión dura hasta cerrar la pestaña o pulsar «Cerrar sesión». La contraseña
es independiente para cada navegador y origen; borrar los datos del sitio
restablece el acceso inicial. No hay recuperación de contraseña.

Este acceso funciona únicamente en el navegador y no protege los archivos ni
los datos: puede eludirse modificando el almacenamiento o accediendo a los
archivos directamente. No publiques ni compartas el contenido sin revisar que
pueda divulgarse. La contraseña inicial es pública y debe cambiarse antes de
entrar.

Las páginas principales se generan con `node sitio/generar.cjs`; la vista
`index.html` (acceso) y sus scripts se mantienen directamente; la página de
inicio se genera como `inicio.html`.
