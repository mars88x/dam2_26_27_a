# Colección de peticiones de Messend contra los emuladores.
# Uso (con los emuladores en marcha):  .\tools\peticiones.ps1
$proyecto = "prueba1-22fe9"
$funciones = "http://127.0.0.1:5001/$proyecto/us-central1"

Write-Host "`n1) Ruta de salud (GET)"
Invoke-RestMethod -Uri "$funciones/salud" | ConvertTo-Json

Write-Host "`n2) Crear un usuario de prueba en el emulador de Auth"
$correo = "peticiones$(Get-Random)@prueba.com"
$clave = "Pw-" + [guid]::NewGuid()
$registro = Invoke-RestMethod -Method Post `
  -Uri "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=falsa" `
  -ContentType "application/json" `
  -Body (@{ email = $correo; password = $clave; returnSecureToken = $true } | ConvertTo-Json)
$cabeceras = @{ Authorization = "Bearer $($registro.idToken)" }

function Reservar($nombre, $headers) {
  Invoke-RestMethod -Method Post -Uri "$funciones/reservar_nombre" `
    -Headers $headers -ContentType "application/json" `
    -Body (@{ data = @{ nombre = $nombre } } | ConvertTo-Json -Depth 3)
}

Write-Host "`n3) reservar_nombre con un nombre válido (debe devolver el nombre)"
Reservar ("prueba" + (Get-Random -Maximum 9999)) $cabeceras | ConvertTo-Json

Write-Host "`n4) reservar_nombre con un nombre inválido (debe fallar)"
try { Reservar "X!" $cabeceras }
catch { Write-Host "Error esperado, código HTTP: $($_.Exception.Response.StatusCode.value__)" }

Write-Host "`n5) reservar_nombre sin sesión (debe fallar)"
try { Reservar "prueba" @{} }
catch { Write-Host "Error esperado, código HTTP: $($_.Exception.Response.StatusCode.value__)" }