"""Prueba de concurrencia: N usuarios intentan reservar el MISMO nombre a la vez.

Uso (con los emuladores en marcha):
  functions\\venv\\Scripts\\python.exe tools\\probar_concurrencia.py reservar_nombre
  functions\\venv\\Scripts\\python.exe tools\\probar_concurrencia.py reservar_nombre_sin_transaccion
"""
import argparse
import threading
import time
import random
from collections import Counter
from concurrent.futures import ThreadPoolExecutor

import requests

PROYECTO = "prueba1-22fe9"
URL_AUTH = (
    "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=falsa"
)
URL_FUNCIONES = f"http://127.0.0.1:5001/{PROYECTO}/us-central1"
URL_FIRESTORE = (
    f"http://127.0.0.1:8080/v1/projects/{PROYECTO}/databases/(default)/documents"
)


def crear_usuario(i: int, sufijo: str):
    """Crea un usuario en el emulador de Auth y devuelve (uid, token)."""
    r = requests.post(
        URL_AUTH,
        json={
            "email": f"user{i}_{sufijo}@prueba.test",
            "password": "123456",
            "returnSecureToken": True,
        },
        timeout=10,
    )
    r.raise_for_status()
    datos = r.json()
    return datos["localId"], datos["idToken"]


def llamar(funcion: str, token: str, nombre: str, barrera: threading.Barrier):
    """Devuelve (código HTTP final, reintentos). Si el servidor responde 503
    (mucha competencia por el mismo documento) se reintenta tras una espera
    aleatoria, como recomienda Firestore ante contención."""
    barrera.wait()
    reintentos = 0
    while True:
        r = requests.post(
            f"{URL_FUNCIONES}/{funcion}",
            json={"data": {"nombre": nombre}},
            headers={"Authorization": f"Bearer {token}"},
            timeout=300,
        )
        if r.status_code != 503 or reintentos >= 8:
            return r.status_code, reintentos
        reintentos += 1
        time.sleep(random.uniform(0.2, 1.0) * reintentos)

def calentar(funcion: str, tokens: list) -> None:
    """El emulador crea un proceso de Python por cada llamada simultánea y si
    arranca muchos a la vez, fallan. Se calienta por escalones (5, 10, 20, 35...)
    con un nombre inválido (se rechaza al instante y no escribe nada), para que
    los procesos ya existan antes de medir."""
    for escalon in (5, 10, 20, 35, len(tokens)):
        k = min(escalon, len(tokens))
        barrera = threading.Barrier(k)
        with ThreadPoolExecutor(max_workers=k) as pool:
            futuros = [pool.submit(llamar, funcion, t, "x", barrera) for t in tokens[:k]]
            for f in futuros:
                f.result()
        print(f"  calentadas {k} llamadas simultáneas")

def perfiles_con_usuario(nombre: str) -> int:
    """Cuenta cuántos perfiles tienen guardado ese nombre de usuario."""
    r = requests.get(
        f"{URL_FIRESTORE}/perfiles?pageSize=500",
        headers={"Authorization": "Bearer owner"},  # el emulador deja leer sin reglas
        timeout=10,
    )
    r.raise_for_status()
    total = 0
    for doc in r.json().get("documents", []):
        usuario = doc.get("fields", {}).get("usuario", {}).get("stringValue")
        if usuario == nombre:
            total += 1
    return total


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("funcion", help="reservar_nombre o reservar_nombre_sin_transaccion")
    parser.add_argument("--llamadas", type=int, default=50)
    args = parser.parse_args()

    sufijo = str(int(time.time()))
    nombre = f"prueba_{sufijo}"
    print(f"Función: {args.funcion} | llamadas a la vez: {args.llamadas} | nombre: {nombre}")

    usuarios = [crear_usuario(i, sufijo) for i in range(args.llamadas)]
    print("Calentando la función (llamadas con nombre inválido)...")
    calentar(args.funcion, [token for _, token in usuarios])
    barrera = threading.Barrier(args.llamadas)

    with ThreadPoolExecutor(max_workers=args.llamadas) as pool:
        futuros = [
            pool.submit(llamar, args.funcion, token, nombre, barrera)
            for _, token in usuarios
        ]
        resultados = [f.result() for f in futuros]
    codigos = [codigo for codigo, _ in resultados]
    total_reintentos = sum(reintentos for _, reintentos in resultados)

    cuenta = Counter(codigos)
    print(f"Respuestas por código HTTP: {dict(cuenta)}")
    print(f"  Aceptadas (200): {cuenta.get(200, 0)}")
    print(f"  Rechazadas, nombre cogido (409): {cuenta.get(409, 0)}")
    otros = sum(v for k, v in cuenta.items() if k not in (200, 409))
    print(f"  Otras: {otros}")
    print(f"Reintentos por contención (503): {total_reintentos}")
    print(f"Perfiles que acabaron con ese nombre: {perfiles_con_usuario(nombre)}")


if __name__ == "__main__":
    main()