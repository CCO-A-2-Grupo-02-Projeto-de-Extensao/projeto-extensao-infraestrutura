# Arandu Digital — abre ou fecha a porta do Arandu no Firewall do Windows.
#
# Chamado pelo painel (arandu.ps1, botão de acesso pela rede) com "Executar
# como administrador". Sem janela: o resultado vai em JSON para o arquivo
# -Resultado, que o painel lê.
#
# Compatível com o Windows PowerShell 5.1; salvo em UTF-8 COM BOM e CRLF.

param(
    [Parameter(Mandatory = $true)][int]$Porta,
    [Parameter(Mandatory = $true)][string]$Resultado,
    [switch]$Fechar
)

$ErrorActionPreference = 'Stop'
$Nome = 'AranduDigital-Rede'
$r = [ordered]@{ regra = ''; desbloqueadas = 0; erro = '' }

try {
    Remove-NetFirewallRule -Name $Nome -ErrorAction SilentlyContinue
    if ($Fechar) {
        $r.regra = 'removida'
    } else {
        # Só a rede local (LocalSubnet): entra quem está no mesmo Wi-Fi ou cabo,
        # quem está na internet não. Vale em qualquer perfil porque o Windows
        # costuma marcar o Wi-Fi como "Rede pública", e uma regra só para
        # "Rede privada" não pegaria.
        New-NetFirewallRule -Name $Nome -DisplayName 'Arandu Digital (acesso pela rede)' `
            -Description 'Criada pelo Painel Arandu: deixa os computadores da rede local abrirem o Arandu Digital.' `
            -Direction Inbound -Action Allow -Protocol TCP -LocalPort $Porta `
            -RemoteAddress LocalSubnet -Profile Any | Out-Null
        $r.regra = 'criada'

        # Regra de bloqueio vence regra de permissão. Se alguém clicou em
        # Cancelar no aviso do Firewall quando um programa do Docker abriu uma
        # porta, o Windows criou um bloqueio para ele: desliga esses bloqueios.
        $pastaDocker = Join-Path $env:ProgramFiles 'Docker'
        foreach ($regra in @(Get-NetFirewallRule -Direction Inbound -Action Block -Enabled True -ErrorAction SilentlyContinue)) {
            $programa = [string]($regra | Get-NetFirewallApplicationFilter).Program
            $programa = [Environment]::ExpandEnvironmentVariables($programa)
            if ($programa -like "$pastaDocker\*") {
                $regra | Disable-NetFirewallRule
                $r.desbloqueadas++
            }
        }
    }
} catch {
    $r.erro = $_.Exception.Message
}

[IO.File]::WriteAllText($Resultado, ($r | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))
