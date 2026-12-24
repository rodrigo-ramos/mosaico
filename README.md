# Mosaico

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

## Usar

| Para | Haz esto |
| --- | --- |
| Abrir el panel | Deja el cursor en el botón verde de una ventana, pulsa ⌃⌥M o haz clic en el icono de la barra de menús |
| Cerrarlo | Esc o clic fuera; desde el botón verde, basta con alejar el cursor |
| Mover una ventana | Con **Mover**, pulsa una zona de cualquier miniatura |
| Acomodar varias | Con **Repartir**, pulsa una miniatura: la ventana activa va a la primera zona y las siguientes visibles en esa pantalla, a las demás |
| Enviar al iPad | Con el iPad como segunda pantalla, elígelo en el panel |
| Crear distribuciones | Engranaje > «Crear o editar distribuciones…» |
| Cambiar espacio, atajo, botón verde o inicio automático | Engranaje del panel, o clic derecho en el icono de la barra de menús |

En el editor, selecciona una zona, divídela en columnas o filas con los botones y arrastra las
líneas para cambiar su tamaño. Las líneas se ajustan solas a fracciones comunes, como ⅓ o ½.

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
| Compilación | `swiftc`, sin proyecto de Xcode ni dependencias externas |

- `Core/`: distribuciones, geometría y guardado. No depende de AppKit.
- `App/`: panel, editor, atajo y movimiento de ventanas.
- `Tests/`: comprobaciones de `Core/`.
- `Recursos/`: icono e `Info.plist`.

Para correr las pruebas:

```bash
swiftc -swift-version 5 Core/*.swift Tests/main.swift -o /tmp/pruebas && /tmp/pruebas
```

## Licencia

[GPLv3](LICENSE). Puedes usar, estudiar, modificar y compartir Mosaico. Si distribuyes una versión
modificada, comparte también su código con la misma licencia.
