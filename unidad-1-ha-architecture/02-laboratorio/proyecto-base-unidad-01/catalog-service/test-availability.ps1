param(
    [Parameter(Mandatory=$true)]
    [string]$OutputFile
)

if ([string]::IsNullOrWhiteSpace($OutputFile)) {
    Write-Host "❌ Error: Debes proporcionar el nombre del archivo de salida" -ForegroundColor Red
    exit 1
}

if (Test-Path $OutputFile) { Remove-Item $OutputFile }

Write-Host "Ejecutando 200 solicitudes a http://localhost:8080/v1/products" -ForegroundColor Cyan

for ($i = 1; $i -le 200; $i++) {
    $tempFile = [System.IO.Path]::GetTempFileName()
    try {
        # Comillas simples: PowerShell no interpreta '%', así curl recibe el formato tal cual.
        # (Con "%%{http_code}" curl escribía el texto literal en lugar del código HTTP y el tiempo.)
        $output = curl.exe -sS -o $tempFile -w '%{http_code} %{time_total}' http://localhost:8080/v1/products 2>$null

        $rawBody = Get-Content -Raw -Path $tempFile 2>$null
        $body = ""
        if ($rawBody) {
            $body = $rawBody -replace "`r?`n", ' '
        }

        $line = "{0:D3} {1} {2}" -f $i, $output, $body
        Add-Content -Path $OutputFile -Value $line
        Write-Host $line
    }
    finally {
        Remove-Item -Force $tempFile -ErrorAction SilentlyContinue
    }
}

Write-Host "`nResultados guardados en: $OutputFile`n" -ForegroundColor Green

$lines = Get-Content $OutputFile
$total = $lines.Count
$success = 0
$http200 = 0

foreach ($line in $lines) {
    if ($line -like '*"status":"SUCCESS"*') { $success++ }
    if ($line -match '^\d+\s+200\s+') { $http200++ }
}

$httpErrors = $total - $http200

Write-Host "Respuestas SUCCESS: $success"
Write-Host "Respuestas HTTP 200: $http200"
Write-Host "Respuestas HTTP distintas de 200: $httpErrors"
Write-Host "Solicitudes totales: $total"

if ($total -gt 0) {
    $availability = [math]::Round($http200 / $total, 4)
    Write-Host "Disponibilidad observada: $availability" -ForegroundColor Yellow
}
