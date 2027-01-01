# Mosaico

**Español** · [English](README.en.md)

App libre de macOS para acomodar ventanas en más divisiones que las del sistema: tercios, sextos,
⅔ + ⅓ y las distribuciones que tú crees. También funciona con el iPad como segunda pantalla.

Aparece al dejar el cursor en el botón verde de una ventana, con un atajo o desde la barra de
menús. No necesita conexión y no envía datos.

## Requisitos

- macOS 13 o posterior. Probada en macOS 26.
- Herramientas de línea de comandos de Apple, que son gratuitas: `xcode-select --install`.
- No hace falta Xcode completo ni cuenta de desarrollador.

## Compilar e instalar

```bash
git clone https://github.com/rodrigo-ramos/mosaico.git
cd mosaico
bash instalar.sh
```

El script compila la app con `swiftc`, la copia en Aplicaciones y la abre. Si faltan las
herramientas de Apple, abre su instalador y espera a que termine.

Después, activa **Mosaico** en Ajustes del Sistema > Privacidad y seguridad > Accesibilidad.
macOS exige ese permiso para mover ventanas de otras apps.

### Actualizar

```bash
git pull
bash instalar.sh
```

Cada compilación cambia la firma local, así que hay que volver a activar el permiso de
Accesibilidad. Si Mosaico ya aparece activada y no responde, apágala y enciéndela.

### Desinstalar

Sal de Mosaico desde su menú y mueve `Mosaico.app` a la Papelera. Los ajustes están en
`~/Library/Application Support/Mosaico`.

## Manual de uso

### 1. Abrir el panel

Hay tres formas de abrirlo:

- **Botón verde:** deja el cursor sobre el botón verde de cualquier ventana. El panel aparece
  encima del menú de macOS y se cierra solo al alejar el cursor.
- **Atajo:** pulsa ⌃⌥M (Control + Opción + M). Se puede cambiar en el menú de opciones.
- **Barra de menús:** haz clic en el icono de Mosaico.

<img src="docs/capturas/boton-verde.png" width="306" alt="Panel de Mosaico abierto sobre el botón verde de una ventana de Finder">

Para cerrarlo, pulsa Esc o haz clic fuera.

### 2. Mover una ventana

Con **Mover** elegido, cada miniatura es una distribución y cada rectángulo dentro de ella es una
zona. Pulsa la zona donde quieres la ventana activa. Al pasar el cursor por una zona, Mosaico
muestra en la pantalla dónde quedará la ventana. Abajo se lee qué ventana se va a mover.

<img src="docs/capturas/panel-mover.png" width="306" alt="Panel en modo Mover con doce distribuciones">

Por ejemplo, la tercera miniatura de la primera fila divide la pantalla en tercios: pulsa su
zona de la izquierda para poner la ventana en el tercio izquierdo.

### 3. Acomodar varias ventanas a la vez

Con **Repartir** elegido, pulsa una miniatura completa. La ventana activa va a la primera zona y
las siguientes ventanas visibles de esa pantalla ocupan las demás, en orden.

<img src="docs/capturas/panel-repartir.png" width="306" alt="Panel en modo Repartir">

### 4. Elegir pantalla o enviar al iPad

Si tienes más de una pantalla, el panel muestra una fila con sus nombres. Elige una antes de
pulsar la zona. Con el iPad como segunda pantalla (Sidecar), aparece como «iPad».

### 5. Opciones

El engranaje del panel, o un clic derecho en el icono de la barra de menús, abre las opciones:

<img src="docs/capturas/menu-opciones.png" width="525" alt="Menú de opciones de Mosaico junto al panel">

| Opción | Para qué sirve |
| --- | --- |
| Crear o editar distribuciones… | Abre el editor |
| Espacio entre ventanas | Sin espacio, pequeño, mediano o grande |
| Atajo para abrir el panel | ⌃⌥M, ⌃⌥V, ⌃⌥⌘M o ⌃⌥Espacio |
| Mostrar en el botón verde | Activa o desactiva el panel al pasar por el botón verde |
| Abrir al iniciar sesión | Abre Mosaico al encender el Mac |

### 6. Crear tus propias distribuciones

En el editor:

1. En **Editar**, deja «Nueva distribución» o elige una incluida para partir de una copia.
2. Pulsa una zona para seleccionarla (queda en azul).
3. Divídela con **2 columnas**, **3 columnas**, **2 filas** o **3 filas**. **Quitar zona** la une
   con su vecina e **Igualar** deja todas las zonas del mismo tamaño.
4. Arrastra las líneas entre zonas para cambiar su tamaño. Se ajustan solas a fracciones comunes,
   como ⅓ o ½. Cada zona muestra su ancho y alto en porcentaje.
5. Escribe un nombre y pulsa **Guardar**.

<img src="docs/capturas/editor.png" width="660" alt="Editor de distribuciones con una zona de dos tercios y dos zonas apiladas">

Tus distribuciones aparecen arriba en el panel, en «Mis distribuciones». Para borrar una, elígela
en **Editar** y pulsa **Eliminar**.

### Idiomas

Mosaico usa el idioma principal de macOS si es uno de estos: español, inglés, francés, alemán,
portugués, italiano, japonés, coreano o chino simplificado. Con cualquier otro idioma principal
se muestra en inglés.

Para probar otro idioma sin cambiar el del Mac:

```bash
open -a Mosaico --args -AppleLanguages "(fr)"
```

## Límites conocidos

- macOS no permite agregar opciones a su menú del botón verde: Mosaico se muestra encima y lo tapa.
  Un clic en el botón sigue activando la pantalla completa.
- Algunas apps tienen un tamaño mínimo mayor que la zona elegida. La ventana puede tapar parte de
  la zona vecina.
- El atajo se elige de una lista; no se puede grabar uno libre.

## Tecnología

| Parte | Tecnología |
| --- | --- |
| Lenguaje | Swift 5 |
| Interfaz | AppKit |
| Mover ventanas | API de Accesibilidad de macOS |
| Atajo global | Carbon (`RegisterEventHotKey`) |
| Inicio automático | ServiceManagement |
| Ajustes | JSON local |
| Idiomas | `Localizable.strings` por idioma; inglés si el del sistema no está |
| Compilación | `swiftc`, sin proyecto de Xcode ni dependencias externas |

- `Core/`: distribuciones, geometría y guardado. No depende de AppKit.
- `App/`: panel, editor, atajo y movimiento de ventanas.
- `Tests/`: comprobaciones de `Core/`.
- `Recursos/`: icono, `Info.plist` y traducciones (`<idioma>.lproj/Localizable.strings`).
- `docs/capturas/`: capturas del manual (`en/` para el manual en inglés).

Para correr las pruebas:

```bash
swiftc -swift-version 5 Core/*.swift Tests/main.swift -o /tmp/pruebas && /tmp/pruebas
```

## Licencia

[GPLv3](LICENSE). Puedes usar, estudiar, modificar y compartir Mosaico. Si distribuyes una versión
modificada, comparte también su código con la misma licencia.
