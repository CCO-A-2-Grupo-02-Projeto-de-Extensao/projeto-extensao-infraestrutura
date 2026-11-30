# Arandu Digital — parte da instalação que precisa de administrador.
#
# Chamado pelo painel (arandu.ps1) com "Executar como administrador", depois
# que ele já baixou os instaladores. Sem janela: o resultado vai em JSON para
# o arquivo -Resultado, que o painel lê.
#
# Compatível com o Windows PowerShell 5.1; salvo em UTF-8 COM BOM e CRLF.

param(
    [Parameter(Mandatory = $true)][string]$Docker,
    [string]$Wsl = '',
    [Parameter(Mandatory = $true)][string]$Usuario,
    [Parameter(Mandatory = $true)][string]$Resultado
)

$ErrorActionPreference = 'Continue'
$r = [ordered]@{ recursos_wsl = ''; wsl_msi = ''; docker = ''; grupo = ''; erro = '' }

function Rodar([string]$exe, [string]$argumentos) {
    return (Start-Process -FilePath $exe -ArgumentList $argumentos -Wait -PassThru -WindowStyle Hidden).ExitCode
}

try {
    # 0 = ok, 3010 = ok mas precisa reiniciar (o painel sempre pede reinício).
    $a = Rodar 'dism.exe' '/online /enable-feature /featurename:Microsoft-Windows-Subsystem-Linux /all /norestart'
    $b = Rodar 'dism.exe' '/online /enable-feature /featurename:VirtualMachinePlatform /all /norestart'
    $r.recursos_wsl = "$a,$b"

    if ($Wsl) { $r.wsl_msi = Rodar 'msiexec.exe' "/i `"$Wsl`" /qn /norestart" }

    $r.docker = Rodar $Docker 'install --quiet --accept-license --backend=wsl-2'

    # Quem usa o Docker precisa estar no grupo docker-users. O instalador põe
    # quem instalou; se o Windows pediu a senha de outro usuário (admin), quem
    # vai usar no dia a dia é o $Usuario.
    & net.exe localgroup docker-users "$Usuario" /add 2>&1 | Out-Null
    $r.grupo = $LASTEXITCODE
} catch {
    $r.erro = $_.Exception.Message
}

[IO.File]::WriteAllText($Resultado, ($r | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))
