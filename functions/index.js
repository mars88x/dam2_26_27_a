// API de pruebas para la actividad AI2 de PSP (se ejecuta solo en el emulador).
// Una única función HTTP "api" que reparte según la ruta:
//   /grande     -> un JSON muy grande (bloque 1: medir red frente a jsonDecode)
//   /recurso    -> un recurso con retardo y fallos a propósito (bloques 2, 3 y 4)
//   /contador   -> cuántas veces se ha pedido cada recurso (bloque 3)
//   /reiniciar  -> pone el contador a cero
const { onRequest } = require('firebase-functions/v2/https');

// Cuántas veces se ha pedido cada id. Vive en memoria mientras el emulador siga abierto.
const llamadas = new Map();

const dormir = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

function manejar(req, res) {
  const ruta = req.path;

  if (ruta === '/grande') {
    // n elementos de mentira (sin datos personales). Con 60000 salen unos 15 MB.
    const n = Number(req.query.n) || 60000;
    const lista = [];
    for (let i = 0; i < n; i++) {
      lista.push({
        id: i,
        titulo: `Mensaje de prueba ${i}`,
        texto: 'Texto de relleno para que el JSON pese bastante y decodificarlo cueste.',
        etiquetas: ['a', 'b', 'c'],
        valor: i * 1.5,
      });
    }
    res.json(lista);
    return;
  }

  if (ruta === '/recurso') {
    const id = String(req.query.id || 'sin-id');
    const ms = Number(req.query.ms) || 0; // retardo artificial
    const fallosIniciales = Number(req.query.fallosIniciales) || 0; // las N primeras llamadas a este id fallan

    // Contar la llamada ANTES de esperar: así se cuentan también las duplicadas.
    const numero = (llamadas.get(id) || 0) + 1;
    llamadas.set(id, numero);
    console.log(`[${new Date().toISOString()}] recurso id=${id} llamada=${numero}`);

    return dormir(ms).then(() => {
      if (numero <= fallosIniciales) {
        res.status(503).json({ error: 'fallo a propósito', id, llamada: numero });
        return;
      }
      res.json({ id, llamada: numero, valor: id.length });
    });
  }

  if (ruta === '/contador') {
    let total = 0;
    let duplicadas = 0; // llamadas que sobran: por cada id, las que pasan de la primera
    const porId = {};
    for (const [id, c] of llamadas) {
      porId[id] = c;
      total += c;
      duplicadas += c - 1;
    }
    res.json({ total, duplicadas, ids: llamadas.size, porId });
    return;
  }

  if (ruta === '/reiniciar') {
    llamadas.clear();
    res.json({ ok: true });
    return;
  }

  res.status(404).json({ error: 'ruta desconocida', ruta });
}

// cors: true para poder llamarla también desde Chrome (la web de Flutter).
exports.api = onRequest({ cors: true }, manejar);
exports._manejar = manejar; // solo para pruebas
