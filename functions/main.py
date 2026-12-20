import re

from datetime import datetime, timedelta, timezone
from firebase_admin import firestore, initialize_app, messaging
from firebase_functions import firestore_fn, https_fn, options, scheduler_fn

# Inicializa el SDK de administrador de Firebase una sola vez
initialize_app()

# Limita cuántas instancias puede crear cada función (evita gastos por error)
options.set_global_options(max_instances=5)

# Nombre de usuario: 3 a 20 caracteres, solo minúsculas, números y guion bajo
PATRON_USUARIO = re.compile(r"^[a-z0-9_]{3,20}$")

def _db():
    # El cliente se crea al usarlo, no al cargar el archivo
    return firestore.client()

def _uid_de(req: https_fn.CallableRequest) -> str:
    """El uid sale del token de Firebase, nunca de lo que mande el cliente."""
    if req.auth is None:
        raise https_fn.HttpsError(
            https_fn.FunctionsErrorCode.UNAUTHENTICATED,
            "Hay que iniciar sesión",
        )
    return req.auth.uid


def _nombre_de(req: https_fn.CallableRequest) -> str:
    datos = req.data if isinstance(req.data, dict) else {}
    nombre = str(datos.get("nombre", "")).strip().lower()
    if not PATRON_USUARIO.match(nombre):
        raise https_fn.HttpsError(
            https_fn.FunctionsErrorCode.INVALID_ARGUMENT,
            "El nombre debe tener de 3 a 20 caracteres: letras, números o _",
        )
    return nombre


def _ya_cogido() -> https_fn.HttpsError:
    return https_fn.HttpsError(
        https_fn.FunctionsErrorCode.ALREADY_EXISTS,
        "Ese nombre de usuario ya está cogido",
    )



@https_fn.on_request()
def salud(req: https_fn.Request) -> https_fn.Response:
    """Ruta de salud: responde si el servicio está vivo."""
    return https_fn.Response(
        '{"estado": "vivo", "servicio": "messend-functions"}',
        status=200,
        mimetype="application/json",
    )

@firestore.transactional
def _reservar(transaccion, db, uid: str, nombre: str) -> None:
    ref_nombre = db.collection("nombres_usuario").document(nombre)
    ref_perfil = db.collection("perfiles").document(uid)

    # En una transacción primero se lee todo y después se escribe
    doc_nombre = ref_nombre.get(transaction=transaccion)
    doc_perfil = ref_perfil.get(transaction=transaccion)

    if doc_nombre.exists and doc_nombre.to_dict().get("uid") != uid:
        raise _ya_cogido()

    anterior = None
    if doc_perfil.exists:
        anterior = doc_perfil.to_dict().get("usuario")

    # Si ya tenía otro nombre, lo libera
    if anterior and anterior != nombre:
        transaccion.delete(db.collection("nombres_usuario").document(anterior))

    transaccion.set(ref_nombre, {"uid": uid})
    transaccion.set(ref_perfil, {"usuario": nombre}, merge=True)


@https_fn.on_call()
def reservar_nombre(req: https_fn.CallableRequest) -> dict:
    """Reserva un nombre de usuario único, dentro de una transacción."""
    uid = _uid_de(req)
    nombre = _nombre_de(req)
    db = _db()
    # Comprobación rápida fuera de la transacción: si el nombre ya es de otro,
    # se responde sin pelear por el documento. La garantía real la da la
    # transacción de abajo, que vuelve a comprobarlo.
    actual = db.collection("nombres_usuario").document(nombre).get()
    if actual.exists and actual.to_dict().get("uid") != uid:
        raise _ya_cogido()
    try:
        _reservar(db.transaction(max_attempts=5), db, uid, nombre)
    except ValueError:
        # Firestore aborta transacciones cuando muchas compiten por el mismo
        # documento y la librería lanza ValueError al agotar los reintentos.
        # Se responde rápido para que el cliente reintente.
        raise https_fn.HttpsError(
            https_fn.FunctionsErrorCode.UNAVAILABLE,
            "Mucha competencia por ese nombre, inténtalo de nuevo",
        )
    return {"usuario": nombre}


@https_fn.on_call()
def reservar_nombre_sin_transaccion(req: https_fn.CallableRequest) -> dict:
    """Igual que la anterior pero SIN transacción. Solo para la prueba del fallo."""
    uid = _uid_de(req)
    nombre = _nombre_de(req)
    db = _db()
    ref_nombre = db.collection("nombres_usuario").document(nombre)
    if ref_nombre.get().exists:
        raise _ya_cogido()
    ref_nombre.set({"uid": uid})
    db.collection("perfiles").document(uid).set({"usuario": nombre}, merge=True)
    return {"usuario": nombre}

def _avisar_menciones(db, autor: str, texto: str, autor_uid: str, mensaje_id: str) -> None:
    """Avisa por push a los usuarios mencionados con @nombre, nunca a todos."""
    nombres = sorted(set(re.findall(r"@([a-z0-9_]{3,20})", texto.lower())))[:5]
    for nombre in nombres:
        doc_nombre = db.collection("nombres_usuario").document(nombre).get()
        if not doc_nombre.exists:
            continue
        uid = doc_nombre.to_dict().get("uid")
        if not uid or uid == autor_uid:
            continue

        ref_aviso = db.collection("avisos").document(f"{mensaje_id}_{uid}")
        previo = ref_aviso.get()
        if previo.exists and previo.to_dict().get("enviado"):
            continue  # el mismo evento llegó dos veces: no se avisa dos veces

        perfil = db.collection("perfiles").document(uid).get()
        token = perfil.to_dict().get("fcmToken") if perfil.exists else None
        titulo = f"{autor or 'Alguien'} te ha mencionado"
        aviso = {
            "uid": uid,
            "titulo": titulo,
            "texto": texto[:100],
            "mensajeId": mensaje_id,
            "enviado": False,
        }
        if not token:
            aviso["error"] = "El usuario no tiene token guardado"
        else:
            try:
                messaging.send(
                    messaging.Message(
                        token=token,
                        notification=messaging.Notification(title=titulo, body=texto[:100]),
                        data={"mensajeId": mensaje_id},
                    )
                )
                aviso["enviado"] = True
            except Exception as e:  # sin credenciales, token caducado...
                aviso["error"] = str(e)[:300]
        ref_aviso.set(aviso)


@firestore_fn.on_document_created(document="mensajes/{mensaje_id}")
def mensaje_creado(
    event: firestore_fn.Event[firestore_fn.DocumentSnapshot | None],
) -> None:
    """Cuando se crea un mensaje: suma 1 al contador y avisa a los mencionados."""
    if event.data is None:
        return
    mensaje_id = event.params["mensaje_id"]
    db = _db()
    db.collection("estadisticas").document("global").set(
        {
            "totalMensajes": firestore.Increment(1),
            "ultimoMensajeId": mensaje_id,
        },
        merge=True,
    )
    datos = event.data.to_dict() or {}
    try:
        _avisar_menciones(
            db,
            str(datos.get("autor", "")),
            str(datos.get("texto", "")),
            str(datos.get("autorUid", "")),
            mensaje_id,
        )
    except Exception as e:
        print(f"No se pudieron enviar los avisos: {e}")

@scheduler_fn.on_schedule(schedule="every 24 hours")
def resumen_diario(event: scheduler_fn.ScheduledEvent) -> None:
    """Función programada: cuenta los mensajes de las últimas 24 h y lo guarda."""
    ahora = datetime.now(timezone.utc)
    desde = ahora - timedelta(hours=24)
    mensajes = (
        _db()
        .collection("mensajes")
        .where("fecha", ">=", desde)
        .stream()
    )
    total = len(list(mensajes))
    _db().collection("estadisticas").document("resumen_diario").set(
        {"mensajesUltimas24h": total, "calculadoEn": ahora}
    )