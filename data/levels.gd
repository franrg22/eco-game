extends RefCounted
## Datos de las plantas. Para crear un nivel nuevo, copia un bloque y dibuja el mapa.
## Leyenda: # muro · . suelo · P inicio · X salida · T terminal · a-d placas · A-D puertas
## Una puerta se abre cuando TODAS las placas de su letra están pulsadas.

const DEMO_END := """Aquí termina la primera entrega.

Más abajo esperan la Sala de Espera, los guardias de CRONOS y la verdad sobre el Eco.

Gracias por jugar."""

const LEVELS := [
	{
		"title": "PLANTA -1 · RECEPCIÓN",
		"loop_time": 30.0,
		"max_echoes": 2,
		"tip": "Pisa la placa rosa y pulsa ESPACIO. En el siguiente bucle, tu eco la pisará por ti.",
		"intro": """En esta ciudad nadie muere de viejo. Se muere de deudas.

CRONOS compra los años que te sobran y se los vende a quien puede pagarlos. A mi hermano Leo le quedaban cuarenta. Los vendió todos. Nunca me dijo para qué.

He robado el Eco: un reloj que hace retroceder treinta segundos. Cada vez que el tiempo vuelve atrás, lo que fui se queda aquí, repitiendo mis pasos.

No están vivos. Pero me ayudan.""",
		"outro": """Mi eco se quedó encima de la placa hasta que se acabó el bucle. No dudó. No preguntó para qué.

Los ecos no tienen miedo. Solo tienen lo que yo hice.""",
		"terminals": [
			"""REGISTRO DE TRANSFERENCIAS · Nº 44.912

Cliente: L. ORTEGA
Años transferidos: 37
Estado: CONSUMIDO

Nota del operador: preguntó si podía quedarse una tarde más para despedirse de su hermana.
Denegado. Una tarde no cotiza.""",
		],
		"map": [
			"############################",
			"########.....###############",
			"########..a..###############",
			"########.....###############",
			"##########.#################",
			"#..........#...............#",
			"#..P.......#...............#",
			"#..........A...........X...#",
			"#....T.....#...............#",
			"#..........#...............#",
			"############################",
		],
	},
	{
		"title": "PLANTA -2 · ARCHIVO",
		"loop_time": 30.0,
		"max_echoes": 3,
		"tip": "La puerta rosa necesita las DOS placas rosas a la vez. La amarilla está al otro lado.",
		"intro": """Cuanto más bajo, más viejo es el tiempo que guardan. Aquí abajo huele a papel y a gente que esperó demasiado.

Una puerta, dos llaves. No puedo estar en dos sitios a la vez.

Pero puedo haber estado.""",
		"outro": """Tres versiones de mí abrieron el camino para que la cuarta pudiera pasar. Ninguna llegó a ver la puerta abierta.

Me pregunto cuántas veces he hecho esto antes.""",
		"terminals": [
			"""DIARIO · Técnico de mantenimiento, turno de noche

Hoy he visto a una mujer cruzar el pasillo tres veces. La misma mujer, los mismos pasos, el mismo gesto al mirar el reloj.

La tercera vez se giró hacia mí, como si supiera que era la tercera vez que la veía.

He pedido el traslado. Aquí abajo el tiempo no pasa. Se acumula.""",
		],
		"map": [
			"################################",
			"#......#............#..........#",
			"#..a...#............#....b.....#",
			"#......#............#..........#",
			"#...........P.......A..........#",
			"#......#............#..........#",
			"#......#............#####B######",
			"########............#..........#",
			"#......#............#.....X....#",
			"#..a................#..........#",
			"#......#..T.........#..........#",
			"################################",
		],
	},
]
