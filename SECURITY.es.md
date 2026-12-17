[English](SECURITY.md) · **Español**

# Política de seguridad

## Versiones con soporte

Solo la versión más reciente publicada en [Releases](../../releases/latest) recibe arreglos de seguridad.

## Cómo reportar una vulnerabilidad

**No abras un *issue* público.** Escríbenos a **contacto@hermanosflorez.com** con el asunto `Seguridad HF Mirror` e incluye:

- Qué encontraste y qué impacto tiene.
- Los pasos para reproducirlo (una prueba de concepto si la tienes).
- La versión de HF Mirror, la de Windows y, si aplica, la de Android.

También puedes usar **Security → Report a vulnerability** de este repositorio (aviso privado de GitHub).

Te confirmaremos que recibimos el reporte en un máximo de **5 días hábiles** y te mantendremos al tanto mientras lo arreglamos. Cuando publiquemos el arreglo te daremos crédito en las notas de la versión, si así lo quieres.

## Qué nos interesa especialmente

- Cualquier forma de que HF Mirror haga peticiones de red que no sean el `version.json` de actualizaciones.
- La verificación de las actualizaciones: SHA-256 del instalador y dominio permitido (`hermanosflorez.com`).
- La ejecución de comandos en el teléfono o el PC a partir de nombres de archivo, rutas o texto del portapapeles (inyección en `adb shell`).
- El manejo del protocolo de scrcpy y de ADB ante datos mal formados.
- El portapapeles: textos marcados como privados por los gestores de contraseñas no deben enviarse solos.

## Fuera de alcance

- Lo que requiere tener ya la depuración USB autorizada para ese PC: ADB da por diseño acceso amplio al teléfono.
- Las vulnerabilidades de scrcpy, FFmpeg o platform-tools. Repórtalas a sus proyectos; avísanos si necesitamos actualizar la versión que usamos.
- El aviso «Windows protegió su PC» por ser un instalador sin firmar.
