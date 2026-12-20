import re
import stripe
from google.api_core.exceptions import AlreadyExists

from datetime import datetime, timedelta, timezone
from firebase_admin import firestore, initialize_app, messaging
from firebase_functions import firestore_fn, https_fn, options, scheduler_fn
from firebase_functions.params import SecretParam

# Inicializa el SDK de administrador de Firebase una sola vez
initialize_app()

# Limita cuÃ¡ntas instancias puede crear cada funciÃ³n (evita gastos por error)
options.set_global_options(max_instances=5)

# Nombre de usuario: 3 a 20 caracteres, solo minÃºsculas, nÃºmeros y guion bajo
PATRON_USUARIO = re.compile(r"^[a-z0-9_]{3,20}$")

def _db():
    # El cliente se crea al usarlo, no al cargar el archivo
    return firestore.client()

def _uid_de(req: https_fn.CallableRequest) -> str:
    """El uid sale del token de Firebase, nunca de lo que mande el cliente."""
    if req.auth is None:
        raise https_fn.HttpsError(
            https_fn.FunctionsErrorCode.UNAUTHENTICATED,
            "Hay que iniciar sesiÃ³n",
        )
    return req.auth.uid


def _nombre_de(req: https_fn.CallableRequest) -> str:
    datos = req.data if isinstance(req.data, dict) else {}
    nombre = str(datos.get("nombre", "")).strip().lower()
    if not PATRON_USUARIO.match(nombre):
        raise https_fn.HttpsError(
            https_fn.FunctionsErrorCode.INVALID_ARGUMENT,
            "El nombre debe tener de 3 a 20 caracteres: letras, nÃºmeros o _",
        )
    return nombre


def _ya_cogido() -> https_fn.HttpsError:
    return https_fn.HttpsError(
        https_fn.FunctionsErrorCode.ALREADY_EXISTS,
        "Ese nombre de usuario ya estÃ¡ cogido",
    )



@https_fn.on_request()
def salud(req: https_fn.Request) -> https_fn.Response:
    """Ruta de salud: responde si el servicio estÃ¡ vivo."""
    return https_fn.Response(
        '{"estado": "vivo", "servicio": "messend-functions"}',
        status=200,
        mimetype="application/json",
    )

@firestore.transactional
def _reservar(transaccion, db, uid: str, nombre: str) -> None:
    ref_nombre = db.collection("nombres_usuario").document(nombre)
    ref_perfil = db.collection("perfiles").document(uid)

    # En una transacciÃ³n primero se lee todo y despuÃ©s se escribe
    doc_nombre = ref_nombre.get(transaction=transaccion)
    doc_perfil = ref_perfil.get(transaction=transaccion)

    if doc_nombre.exists and doc_nombre.to_dict().get("uid") != uid:
        raise _ya_cogido()

    anterior = None
    if doc_perfil.exists:
        anterior = doc_perfil.to_dict().get("usuario")

    # Si ya tenÃ­a otro nombre, lo libera
    if anterior and anterior != nombre:
        transaccion.delete(db.collection("nombres_usuario").document(anterior))

    transaccion.set(ref_nombre, {"uid": uid})
    transaccion.set(ref_perfil, {"usuario": nombre}, merge=True)


@https_fn.on_call()
def reservar_nombre(req: https_fn.CallableRequest) -> dict:
    """Reserva un nombre de usuario Ãºnico, dentro de una transacciÃ³n."""
    uid = _uid_de(req)
    nombre = _nombre_de(req)
    db = _db()
    # ComprobaciÃ³n rÃ¡pida fuera de la transacciÃ³n: si el nombre ya es de otro,
    # se responde sin pelear por el documento. La garantÃ­a real la da la
    # transacciÃ³n de abajo, que vuelve a comprobarlo.
    actual = db.collection("nombres_usuario").document(nombre).get()
    if actual.exists and actual.to_dict().get("uid") != uid:
        raise _ya_cogido()
    try:
        _reservar(db.transaction(max_attempts=5), db, uid, nombre)
    except ValueError:
        # Firestore aborta transacciones cuando muchas compiten por el mismo
        # documento y la librerÃ­a lanza ValueError al agotar los reintentos.
        # Se responde rÃ¡pido para que el cliente reintente.
        raise https_fn.HttpsError(
            https_fn.FunctionsErrorCode.UNAVAILABLE,
            "Mucha competencia por ese nombre, intÃ©ntalo de nuevo",
        )
    return {"usuario": nombre}


@https_fn.on_call()
def reservar_nombre_sin_transaccion(req: https_fn.CallableRequest) -> dict:
    """Igual que la anterior pero SIN transacciÃ³n. Solo para la prueba del fallo."""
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
            continue  # el mismo evento llegÃ³ dos veces: no se avisa dos veces

        privado = (
            db.collection("perfiles")
            .document(uid)
            .collection("privado")
            .document("fcm")
            .get()
        )
        token = privado.to_dict().get("fcmToken") if privado.exists else None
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
    """FunciÃ³n programada: cuenta los mensajes de las Ãºltimas 24 h y lo guarda."""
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

STRIPE_SECRET_KEY = SecretParam("STRIPE_SECRET_KEY")
STRIPE_WEBHOOK_SECRET = SecretParam("STRIPE_WEBHOOK_SECRET")


@https_fn.on_call(secrets=[STRIPE_SECRET_KEY])
def crear_pago(req: https_fn.CallableRequest):
    if req.auth is None:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.UNAUTHENTICATED,
                                  "Tienes que iniciar sesiÃ³n.")
    uid = req.auth.uid
    stripe.api_key = STRIPE_SECRET_KEY.value
    # El importe y el producto los fija el servidor; el cliente no manda nada.
    sesion = stripe.checkout.Session.create(
        mode="payment",
        line_items=[{
            "price_data": {
                "currency": "eur",
                "unit_amount": 500,
                "product_data": {"name": "DonaciÃ³n a Messend"},
            },
            "quantity": 1,
        }],
        client_reference_id=uid,
        payment_intent_data={"metadata": {"uid": uid}},
        success_url="http://localhost:5050/",
        cancel_url="http://localhost:5050/",
    )
    return {"url": sesion.url}




@https_fn.on_request(secrets=[STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET])
def stripe_webhook(req: https_fn.Request) -> https_fn.Response:
    if req.method != "POST":
        return https_fn.Response("MÃ©todo no permitido", status=405)
    firma = req.headers.get("Stripe-Signature", "")
    try:
        # Lanza error si el cuerpo no es vÃ¡lido o si la firma no es de Stripe.
        evento = stripe.Webhook.construct_event(
            req.get_data(), firma, STRIPE_WEBHOOK_SECRET.value)
    except Exception:
        return https_fn.Response("Firma no vÃ¡lida", status=400)

    db = firestore.client()
    tipo = evento["type"]
    obj = evento["data"]["object"].to_dict()

    if tipo == "checkout.session.completed" and obj.get("payment_status") == "paid":
        ref = db.collection("pedidos").document(obj["id"])
        datos = {
            "uid": obj.get("client_reference_id"),
            "importe": obj.get("amount_total"),
            "moneda": obj.get("currency"),
            "estado": "pagado",
            "fecha": firestore.SERVER_TIMESTAMP,
        }
        try:
            ref.create(datos)
        except AlreadyExists:
            pass  # Stripe ha reenviado un pedido ya registrado
    elif tipo == "payment_intent.payment_failed":
        error = (obj.get("last_payment_error") or {}).get("message", "")
        db.collection("pagos_fallidos").document(obj["id"]).set({
            "uid": (obj.get("metadata") or {}).get("uid"),
            "motivo": error,
            "fecha": firestore.SERVER_TIMESTAMP,
        })
    return https_fn.Response("ok", status=200)
