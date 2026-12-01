# La Última Piedra

RPG por turnos de terror basado en la leyenda de Cantuña (Quito, 1574). PyWeekend 19 · ESPOL.
Motor: **Godot 4.7** (GDScript, renderer Compatibility para web).

**Jugar:** https://samperoula.github.io/goooooo/

## Cómo está armado

El juego corre **dentro de un televisor**: `escenas/main.tscn` dibuja la TV y la pantalla es un
`SubViewport` de 640×360. Al presionar **INICIAR** (o Enter) se enciende y empieza la intro.

> ⚠️ Para cambiar de escena usa siempre `Juego.cambiar_escena("res://...")`, nunca
> `get_tree().change_scene_to_file()` (eso cambiaría la TV entera).

```
escenas/
  main.tscn               TV + pantalla (HUD, diálogo y fundido viven aquí)
  intro.tscn              lluvia + título
  player.tscn             Cantuña
  batalla.tscn            batalla por turnos (genérica)
  final.tscn              finales / fin de la demo
  niveles/
    nivel1_taller.tscn    fraile → puzzle de planos → pacto
    nivel2_cantera.tscn   demonios, obrero, altar, oferta 1, arena del Capataz
    nivel3_criptas.tscn   laberinto (mapa en texto dentro del script), almas, Escribano
    nivel4_atrio.tscn     columnas, mirada del diablo, piedra falsa, Lucifer
scripts/
  datos.gd     (autoload) enemigos, ataques, defensas, colores → BALANCEAR AQUÍ
  estado.gd    (autoload) Vida, Alma, Sospecha, herramientas, decisiones
  juego.gd     (autoload) cambio de escena, batallas, diálogos, finales
  nivel.gd     base de todos los niveles
  batalla.gd   lógica del combate
  objetos/     pared, interactuable, altar, enemigo_mapa, puerta, figura
  ui/          hud, dialogo, fade, puzzle_planos, tv, crt.gdshader
resources/     sprites (Cantuña, piso, boceto de la TV)
```

## Recetas rápidas

| Quiero… | Cómo |
|---|---|
| Un diálogo | `await Juego.decir([["Fraile", "Hola"], ["Cantuña", "..."]])` |
| Una decisión | `var i = await Juego.preguntar("Diablo", "¿Aceptas?", ["No", "Sí"])` |
| Una pared/mueble | Instanciar nodo `StaticBody2D` con `objetos/pared.gd`, ajustar `tamano` |
| Algo para interactuar | `Area2D` con `objetos/interactuable.gd`; texto simple en `lineas` ("Quien: texto") o conectar la señal `interactuado` |
| Un enemigo en el mapa | `Area2D` con `objetos/enemigo_mapa.gd`, `id_enemigo` = clave de `Datos.ENEMIGOS` |
| Un enemigo nuevo | Agregarlo en `Datos.ENEMIGOS` (y sus ataques en `Datos.ATAQUES`) |
| Bajar/subir barras | `Estado.vida -= 10`, `Estado.alma -= 20`, `Estado.sospecha += 15` y luego `Juego.revisar_final()` |

## Estado: juego completo jugable de principio a fin ✅
- TV con INICIAR, encendido CRT, perilla de volumen, pantalla completa (F11)
- Intro → Nivel 1 (taller) → Nivel 2 (cantera + jefe El Capataz) → Nivel 3 (criptas, sigilo) → Nivel 4 (atrio + Lucifer) → finales y créditos
- Batallas: cargador (normal), Capataz (3 piedras + Cortar cuerda), almas en pena (Hablar), Lucifer (6 campanadas + Citar cláusula)
- Sigilo: conos de visión que las paredes tapan, Escribano que oye pasos (Shift = sigilo)
- 3 ofertas del diablo, obrero, fraile falso, 3 páginas del contrato, 3 altares (checkpoints)
- Vida/Alma/Sospecha, rosario, revivir (−25 Alma), alucinaciones con Alma baja
- 4 finales: Salvación, Verdad oculta (secreto), Condenación por Alma, Condenación por Sospecha
- **Música andina de terror 100% original** (quena, rondador, charango, bombo legüero, campanas), compuesta y
  sintetizada por `herramientas/generar_musica.py` → `sonidos/musica/*.ogg`. Sin derechos de terceros (CC0).
- **Arte pixel original** (`herramientas/generar_arte.py`): Cantuña con poncho rojo y sombrero de paño, retablos
  dorados quiteños, criptas con lápidas y calaveras, atrio de piedra andesita y fachada de San Francisco.
- Palabras en **kichwa** en los diálogos (con traducción) y glosario en los créditos.

## Para el equipo (pendiente)
- **Arte:** reemplazar formas provisionales por sprites: `objetos/figura.gd` (NPCs), `objetos/vigia.gd` (almas/diablo),
  `objetos/escribano.gd`, `DibujoEnemigo` en `batalla.gd`, `ui/tv.gd` (la TV). Cantuña: animaciones arriba/abajo.
- **Historia:** revisar textos (están en los scripts de cada nivel y en `datos.gd`). Nombres en créditos (`final.gd`).
- **Audio:** música/efectos Creative Commons → `Sonido.ARCHIVOS` en `scripts/sonido.gd`.
- **Pruebas:** jugar con 2–3 personas y medir que dure menos de 15 min (el tiempo sale en la pantalla final).

Hecho con Godot 4.7 (debería abrir también en 4.4+).

## Publicar en GitHub Pages
Proyecto → Exportar → **Web** (Thread Support desactivado) → exporta a `index.html` en la raíz. Hacer commit y push.
