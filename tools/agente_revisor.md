# Agente revisor de funciones del servidor

Solo lectura. No modifiques ningún archivo.

Lee `functions/main.py` y `firestore.rules`. Para CADA función del servidor
responde dos preguntas:

1. Si el cliente miente: qué puede mandar un cliente malicioso o con errores
   (tipos incorrectos, campos que faltan, cadenas enormes, el uid de otro,
   sin sesión, llamadas repetidas) y qué hace la función.
2. Si llegan dos llamadas a la vez: qué pasa si la misma función se ejecuta
   dos veces a la vez, o si el mismo evento de un disparador se entrega dos
   veces (los disparadores se entregan al menos una vez).

Informa solo de hallazgos reales con número de línea, ordenados por gravedad,
cada uno con un arreglo de una línea. Si una función está bien, dilo en una
línea. Indica también si las reglas de Firestore dejan al cliente escribir
campos que solo debe escribir el servidor. Máximo 350 palabras.