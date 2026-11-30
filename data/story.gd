extends RefCounted
## Cinemáticas y finales. Cada plano: escena (carpeta en assets/cinematics), rótulo, frases,
## movimiento de cámara "pan" [x, y] en píxeles y "zoom" [inicio, fin].

const INTRO := [
	{
		"scene": "ciudad", "caption": "MERIDIANA", "pan": [-90, 10], "zoom": [1.0, 1.07],
		"lines": [
			"En Meridiana, el tiempo es dinero.",
			"Literalmente.",
			"Los ricos compran años. Los pobres los venden para pagar el alquiler, una deuda, una medicina.",
			"Y CRONOS se queda con la diferencia.",
		],
	},
	{
		"scene": "leo", "caption": "LEO ORTEGA  ·  37 AÑOS VENDIDOS", "pan": [60, 0], "zoom": [1.06, 1.0],
		"lines": [
			"Mi hermano Leo vendió todos los suyos.",
			"Desde entonces respira, pero no despierta. Los llaman consumidos.",
			"Nunca me dijo por qué lo hizo.",
		],
	},
	{
		"scene": "eco", "caption": "EL ECO", "pan": [0, -30], "zoom": [1.0, 1.12], "dust": [0.5, 0.95, 1.0],
		"lines": [
			"Esto es el Eco. Un prototipo de CRONOS. Lo robé.",
			"Hace retroceder treinta segundos.",
			"Y cada vez que lo hace, deja atrás una copia de mí que repite lo que hice.",
			"Voy a bajar hasta el fondo de la torre y voy a recuperar los años de Leo.",
			"Cueste lo que cueste.",
		],
	},
]

const CUTSCENES := {
	"sala": [
		{
			"scene": "sala", "caption": "SALA DE ESPERA  ·  CAMA 114", "pan": [-80, 0], "zoom": [1.0, 1.05], "dust": [0.7, 0.9, 0.75],
			"lines": [
				"Leo tenía la misma cara. No había envejecido ni un día.",
				"Los consumidos no envejecen. No se puede envejecer sin tiempo.",
				"Leí el contrato tres veces.",
				"Treinta y siete años por el corazón de una niña de nueve.",
				"El mío.",
			],
		},
		{
			"scene": "leo", "caption": "", "pan": [-40, 0], "zoom": [1.1, 1.02],
			"lines": [
				"Yo era la deuda.",
				"Toda mi vida ha sido suya. Cada mañana. Cada error. Cada vez que me di la vuelta en la cama para dormir cinco minutos más.",
				"Y él me dejó una nota: «No te los di para que me los devolvieras».",
				"Debería haberme dado la vuelta. Debería haber salido de aquí.",
				"Seguí bajando.",
			],
		},
	],
}

const ENDING_VIDA := [
	{
		"scene": "nucleo", "caption": "EL NÚCLEO", "pan": [0, -40], "zoom": [1.0, 1.1],
		"lines": [
			"Abrí el Núcleo desde dentro.",
			"Cuatro millones de años salieron disparados hacia arriba, buscando a sus dueños.",
			"Mis ecos se fueron apagando uno a uno. Por fin podían dejar de repetir.",
		],
	},
	{
		"scene": "final_vida", "caption": "MERIDIANA  ·  AMANECER", "pan": [70, -20], "zoom": [1.0, 1.06],
		"lines": [
			"Leo despertó al amanecer con toda una vida por delante.",
			"Nunca sabrá cuántos bucles me costó llegar hasta él. Fueron pocos. Me alegro.",
			"Yo me quedé dentro, sosteniendo la puerta. Un eco más.",
			"No me importa.",
			"Pasé tanto tiempo intentando ganar tiempo que olvidé que ya lo tenía.",
			"Leo no lo olvidará. Lo va a vivir.",
		],
	},
]

const ENDING_TARDE := [
	{
		"scene": "nucleo", "caption": "EL NÚCLEO", "pan": [0, -40], "zoom": [1.0, 1.1],
		"lines": [
			"Abrí el Núcleo desde dentro.",
			"El tiempo de la ciudad salió hacia arriba, buscando a sus dueños.",
			"Pero en la Reserva Ortega casi no quedaba nada.",
			"Me lo había gastado yo, bucle a bucle, intentando hacerlo perfecto.",
		],
	},
	{
		"scene": "final_tarde", "caption": "UNA TARDE", "pan": [-60, 0], "zoom": [1.04, 1.0],
		"lines": [
			"A Leo le quedó una tarde.",
			"La misma tarde que pidió hace años para despedirse de mí, y que CRONOS le negó porque no cotizaba.",
			"La pasamos en la colina, mirando la ciudad. Él con su último sol. Yo, transparente.",
			"No hablamos del tiempo. Hablamos de cuando éramos pequeños.",
			"Fue suficiente.",
			"No debería haber hecho falta que fuera suficiente.",
		],
	},
]

const CREDITS := "Una historia sobre el tiempo que nos dan.\n\nDiseño, programación, arte y textos: creado con Claude Code.\nFuentes: Chakra Petch, Cormorant Garamond y VT323 (SIL Open Font License).\n\nGracias por jugar.\n\nNo repitas tanto. Vive."


static func reserve_summary(loops: int, reserve_text: String, good: bool) -> String:
	var text := "Bucles usados: %d\nTiempo que quedaba en la Reserva Ortega: %s\n\n" % [loops, reserve_text]
	if good:
		text += "Gastaste poco. Cada intento que no repetiste fue tiempo que Leo podrá vivir."
	else:
		text += "Cada bucle salió de los años de Leo. Intentaste hacerlo perfecto, y eso tuvo un precio."
	return text
