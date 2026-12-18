from firebase_admin import initialize_app
from firebase_functions import https_fn, options

# Inicializa el SDK de administrador de Firebase una sola vez
initialize_app()

# Limita cuántas instancias puede crear cada función (evita gastos por error)
options.set_global_options(max_instances=5)


@https_fn.on_request()
def salud(req: https_fn.Request) -> https_fn.Response:
    """Ruta de salud: responde si el servicio está vivo."""
    return https_fn.Response(
        '{"estado": "vivo", "servicio": "messend-functions"}',
        status=200,
        mimetype="application/json",
    )