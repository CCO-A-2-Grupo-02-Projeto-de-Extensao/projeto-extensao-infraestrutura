# Arandu Digital — painel da instalação local no Windows.
#
# Uma janela só, aberta pelo "Instalar Arandu.bat" (e depois pelo atalho
# "Painel Arandu" da Área de Trabalho):
#   - sem .env       -> tela de instalação em dois passos: acesso do Diretor e
#                       e-mail do sistema (conta Gmail do clube + senha de app);
#   - sem Docker     -> baixa e instala o Docker Desktop + WSL (pede admin uma
#                       vez, via scripts\instalar-docker.ps1) e pede reinício;
#                       depois do reinício a janela abre sozinha e termina;
#   - instalado      -> painel com Ligar/Desligar, backup, senha, e-mail, atualizar...
#
# A conta de e-mail é de quem instala: o painel testa a senha de app mandando
# um e-mail para a própria conta antes de gravar no .env. Dá para instalar sem
# e-mail e configurar depois pelo botão "E-mail do sistema".
#
# Por padrão só este PC abre o Arandu (127.0.0.1). O botão "Usar em outros
# computadores" troca ARANDU_ENDERECO para 0.0.0.0 e cria uma regra no
# Firewall do Windows só para a rede local (scripts\rede.ps1, como admin).
#
# Compatível com o Windows PowerShell 5.1 (o que vem no Windows 10/11).
# O arquivo precisa ficar em UTF-8 COM BOM e CRLF, senão o 5.1 lê os acentos
# errado.
#
# A janela não pode travar enquanto o Docker trabalha: todo programa externo
# roda pelo Rodar, que lê a saída aos poucos e chama DoEvents entre leituras.

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$Raiz = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $Raiz
# Pasta vinda de um .zip baixado: o Windows marca cada arquivo como "veio da
# internet" e pergunta "Executar?" toda vez que o .bat abre, inclusive no
# RunOnce depois do reinício do Docker. Quem chegou aqui já confirmou uma vez.
Get-ChildItem -LiteralPath $Raiz, $PSScriptRoot -File -ErrorAction SilentlyContinue |
    Unblock-File -ErrorAction SilentlyContinue
$ArquivoEnv = Join-Path $Raiz '.env'
$PastaBackups = Join-Path $Raiz 'backups'
$PastaBanco = Join-Path $Raiz 'banco'
$ArquivoLog = Join-Path $Raiz 'painel.log'
$MarcaReinicio = Join-Path $Raiz '.reinicio-pendente'
$Bat = Join-Path $Raiz 'Instalar Arandu.bat'
$Icone = Join-Path $PSScriptRoot 'arandu.ico'
$Logo = Join-Path $PSScriptRoot 'logo.png'
$DockerDesktopExe = Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe'
$UrlSchema = 'https://raw.githubusercontent.com/CCO-A-2-Grupo-02-Projeto-de-Extensao/projeto-extensao-backend/main/bdClubeDesbravadores.sql'
$ChavesEnv = @('ARANDU_PORTA', 'ARANDU_ENDERECO', 'MYSQL_ROOT_PASSWORD', 'JWT_SECRET', 'RABBITMQ_PASSWORD',
               'EMAIL_SERVIDOR', 'EMAIL_PORTA', 'EMAIL_USUARIO', 'EMAIL_SENHA',
               'ADMIN_NOME', 'ADMIN_EMAIL', 'ADMIN_SENHA', 'ADMIN_REDEFINIR',
               # Opcionais (vazias = imagens do Docker Hub); só para testes.
               'ARANDU_BACKEND_IMAGEM', 'ARANDU_FRONTEND_IMAGEM')
# Página do Google onde se cria a senha de app (exige verificação em duas etapas).
$UrlSenhaApp = 'https://myaccount.google.com/apppasswords'

$script:Ocupado = $false
$script:Encerrar = $false
$script:UltimaSaida = ''
$script:UltimaAcao = $null
$script:UltimoTitulo = ''
$script:AbrirNoFim = $false

# Uma janela por vez: dois painéis mexendo no Docker juntos se atrapalham.
$criado = $false
$script:Trava = New-Object Threading.Mutex($true, 'Local\AranduDigitalPainel', [ref]$criado)
if (-not $criado) {
    # Já tem um painel aberto: traz ele para a frente em vez de abrir outro.
    Add-Type -Namespace Arandu -Name Janela -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
'@
    $outro = Get-Process -Name powershell -ErrorAction SilentlyContinue |
             Where-Object { $_.Id -ne $PID -and $_.MainWindowTitle -eq 'Arandu Digital' } | Select-Object -First 1
    if ($outro) {
        [Arandu.Janela]::ShowWindow($outro.MainWindowHandle, 9) | Out-Null   # 9 = restaurar
        [Arandu.Janela]::SetForegroundWindow($outro.MainWindowHandle) | Out-Null
    } else {
        [Windows.Forms.MessageBox]::Show('O painel do Arandu já está aberto (veja na barra de tarefas).',
            'Arandu Digital', 'OK', 'Information') | Out-Null
    }
    exit
}

# O log não cresce para sempre.
if ((Test-Path -LiteralPath $ArquivoLog) -and (Get-Item -LiteralPath $ArquivoLog).Length -gt 2MB) {
    Remove-Item -LiteralPath $ArquivoLog -Force -ErrorAction SilentlyContinue
}

# ================================================================ aparência

function Cor([string]$hex) { return [Drawing.ColorTranslator]::FromHtml($hex) }
$Cores = @{
    Vinho       = Cor '#6e1b24'
    VinhoEscuro = Cor '#4a151b'
    Creme       = Cor '#f7f3ef'
    Branco      = Cor '#ffffff'
    Carvao      = Cor '#1f191a'
    Cinza       = Cor '#6b6365'
    Borda       = Cor '#ddd3cb'
    Hover       = Cor '#efe7e0'
    Verde       = Cor '#2e7d32'
    Vermelho    = Cor '#b3261e'
    Ambar       = Cor '#8a5a00'
}
$Fonte = New-Object Drawing.Font('Segoe UI', 10)
$FontePequena = New-Object Drawing.Font('Segoe UI', 9)
$FonteForte = New-Object Drawing.Font('Segoe UI Semibold', 10)
$FonteSubtitulo = New-Object Drawing.Font('Segoe UI Semibold', 13)
$FonteTitulo = New-Object Drawing.Font('Segoe UI Semibold', 20)

function Novo-Rotulo([string]$texto, [int]$x, [int]$y, [int]$largura, [int]$altura = 0, $fonteTexto = $null, $corTexto = $null) {
    if (-not $fonteTexto) { $fonteTexto = $Fonte }
    if (-not $corTexto) { $corTexto = $Cores.Carvao }
    $l = New-Object Windows.Forms.Label
    $l.Text = $texto
    $l.Font = $fonteTexto
    $l.ForeColor = $corTexto
    $l.BackColor = [Drawing.Color]::Transparent
    $l.Location = New-Object Drawing.Point($x, $y)
    if ($altura -gt 0) {
        $l.Size = New-Object Drawing.Size($largura, $altura)
    } else {
        $l.AutoSize = $true
        $l.MaximumSize = New-Object Drawing.Size($largura, 0)
    }
    return $l
}

function Novo-Botao([string]$texto, [int]$x, [int]$y, [int]$largura, [int]$altura, [switch]$Primario) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $texto
    $b.SetBounds($x, $y, $largura, $altura)
    $b.FlatStyle = 'Flat'
    $b.Cursor = [Windows.Forms.Cursors]::Hand
    $b.UseVisualStyleBackColor = $false
    if ($Primario) {
        $b.BackColor = $Cores.Vinho
        $b.ForeColor = $Cores.Branco
        $b.Font = $FonteForte
        $b.FlatAppearance.BorderSize = 0
        $b.FlatAppearance.MouseOverBackColor = $Cores.VinhoEscuro
        $b.FlatAppearance.MouseDownBackColor = $Cores.VinhoEscuro
    } else {
        $b.BackColor = $Cores.Branco
        $b.ForeColor = $Cores.Carvao
        $b.Font = $Fonte
        $b.FlatAppearance.BorderColor = $Cores.Borda
        $b.FlatAppearance.MouseOverBackColor = $Cores.Hover
        $b.FlatAppearance.MouseDownBackColor = $Cores.Borda
    }
    return $b
}

function Novo-Link([string]$texto, [int]$x, [int]$y) {
    $l = New-Object Windows.Forms.LinkLabel
    $l.Text = $texto
    $l.Font = $FontePequena
    $l.AutoSize = $true
    $l.Location = New-Object Drawing.Point($x, $y)
    $l.LinkColor = $Cores.Vinho
    $l.ActiveLinkColor = $Cores.VinhoEscuro
    $l.BackColor = [Drawing.Color]::Transparent
    return $l
}

function Nova-Caixa([int]$x, [int]$y, [int]$largura, [switch]$Senha) {
    $t = New-Object Windows.Forms.TextBox
    $t.Font = $Fonte
    $t.Location = New-Object Drawing.Point($x, $y)
    $t.Width = $largura
    $t.UseSystemPasswordChar = [bool]$Senha
    return $t
}

function Nova-Pagina {
    $p = New-Object Windows.Forms.Panel
    $p.SetBounds(0, 100, 600, 470)
    $p.BackColor = $Cores.Creme
    $p.Visible = $false
    return $p
}

# ================================================================ janela

$Form = New-Object Windows.Forms.Form
$Form.Text = 'Arandu Digital'
$Form.ClientSize = New-Object Drawing.Size(600, 570)
$Form.FormBorderStyle = 'FixedSingle'
$Form.MaximizeBox = $false
$Form.StartPosition = 'CenterScreen'
$Form.BackColor = $Cores.Creme
$Form.Font = $Fonte
if (Test-Path -LiteralPath $Icone) { $Form.Icon = New-Object Drawing.Icon($Icone) }

$Topo = New-Object Windows.Forms.Panel
$Topo.SetBounds(0, 0, 600, 96)
$Topo.BackColor = $Cores.Branco
$Form.Controls.Add($Topo)
$Faixa = New-Object Windows.Forms.Panel
$Faixa.SetBounds(0, 96, 600, 4)
$Faixa.BackColor = $Cores.Vinho
$Form.Controls.Add($Faixa)

if (Test-Path -LiteralPath $Logo) {
    $ImgLogo = New-Object Windows.Forms.PictureBox
    $ImgLogo.SetBounds(18, 8, 80, 80)
    $ImgLogo.SizeMode = 'Zoom'
    $ImgLogo.Image = [Drawing.Image]::FromFile($Logo)
    $Topo.Controls.Add($ImgLogo)
}
$Topo.Controls.Add((Novo-Rotulo 'Arandu Digital' 108 14 460 0 $FonteTitulo $Cores.VinhoEscuro))
$LblStatus = Novo-Rotulo '' 111 58 470 22 $Fonte $Cores.Cinza
$Topo.Controls.Add($LblStatus)

# ---------------------------------------------------------------- página: instalar

$PgInstalar = Nova-Pagina
$PgInstalar.Controls.Add((Novo-Rotulo 'Vamos instalar o Arandu neste computador' 28 22 544 0 $FonteSubtitulo $Cores.VinhoEscuro))
$PgInstalar.Controls.Add((Novo-Rotulo 'Primeiro, crie o acesso do Diretor. Guarde bem o e-mail e a senha: são eles que você vai usar para entrar no sistema.' 28 56 544))
$PgInstalar.Controls.Add((Novo-Rotulo 'Seu nome' 28 110 544 0 $FonteForte))
$TxtNome = Nova-Caixa 28 132 544
$PgInstalar.Controls.Add($TxtNome)
$PgInstalar.Controls.Add((Novo-Rotulo 'Seu e-mail (vai ser o login)' 28 168 544 0 $FonteForte))
$TxtEmail = Nova-Caixa 28 190 544
$PgInstalar.Controls.Add($TxtEmail)
$PgInstalar.Controls.Add((Novo-Rotulo 'Crie uma senha (mínimo 8 caracteres)' 28 226 262 0 $FonteForte))
$TxtSenha = Nova-Caixa 28 248 262 -Senha
$PgInstalar.Controls.Add($TxtSenha)
$PgInstalar.Controls.Add((Novo-Rotulo 'Repita a senha' 310 226 262 0 $FonteForte))
$TxtSenha2 = Nova-Caixa 310 248 262 -Senha
$PgInstalar.Controls.Add($TxtSenha2)
$LblAvisoDocker = Novo-Rotulo '' 28 294 544 70 $FontePequena $Cores.Ambar
$PgInstalar.Controls.Add($LblAvisoDocker)
$LblErroInstalar = Novo-Rotulo '' 28 368 380 50 $Fonte $Cores.Vermelho
$PgInstalar.Controls.Add($LblErroInstalar)
$BtnInstalar = Novo-Botao 'Continuar' 432 404 140 42 -Primario
$PgInstalar.Controls.Add($BtnInstalar)
$Form.Controls.Add($PgInstalar)

# ---------------------------------------------------------------- página: e-mail (2º passo da instalação)

$TextoSenhaApp = ('Os e-mails saem de uma conta Gmail do clube, que precisa de uma senha de app: ' +
                  'uma senha de 16 letras que o Google cria só para o Arandu. A senha normal do Gmail não funciona aqui.')
$PgEmail = Nova-Pagina
$PgEmail.Controls.Add((Novo-Rotulo 'Agora, o e-mail do sistema' 28 22 544 0 $FonteSubtitulo $Cores.VinhoEscuro))
$PgEmail.Controls.Add((Novo-Rotulo ('O Arandu manda e-mails com os eventos da agenda e os avisos de documentos. ' + $TextoSenhaApp) 28 56 544))
$LnkSenhaApp = Novo-Link 'Criar a senha de app no Google (passo a passo no manual, capítulo 2)' 28 136
$PgEmail.Controls.Add($LnkSenhaApp)
$PgEmail.Controls.Add((Novo-Rotulo 'Conta Gmail do clube' 28 170 544 0 $FonteForte))
$TxtGmail = Nova-Caixa 28 192 544
$PgEmail.Controls.Add($TxtGmail)
$PgEmail.Controls.Add((Novo-Rotulo 'Senha de app (16 letras)' 28 228 262 0 $FonteForte))
$TxtSenhaApp = Nova-Caixa 28 250 262 -Senha
$PgEmail.Controls.Add($TxtSenhaApp)
$ChkMostrarSenhaApp = New-Object Windows.Forms.CheckBox
$ChkMostrarSenhaApp.Text = 'Mostrar a senha'
$ChkMostrarSenhaApp.Font = $FontePequena
$ChkMostrarSenhaApp.AutoSize = $true
$ChkMostrarSenhaApp.BackColor = [Drawing.Color]::Transparent
$ChkMostrarSenhaApp.Location = New-Object Drawing.Point(306, 252)
$PgEmail.Controls.Add($ChkMostrarSenhaApp)
$LblTesteEmail = Novo-Rotulo 'Ao clicar em Instalar, o Arandu manda um e-mail de teste para essa conta, para conferir a senha.' 28 286 544 0 $FontePequena $Cores.Cinza
$PgEmail.Controls.Add($LblTesteEmail)
$LblErroEmail = Novo-Rotulo '' 28 322 544 70 $Fonte $Cores.Vermelho
$PgEmail.Controls.Add($LblErroEmail)
$LnkSemEmail = Novo-Link 'Instalar sem e-mail por enquanto' 28 418
$PgEmail.Controls.Add($LnkSemEmail)
$BtnVoltarEmail = Novo-Botao 'Voltar' 284 404 140 42
$PgEmail.Controls.Add($BtnVoltarEmail)
$BtnInstalarEmail = Novo-Botao 'Instalar' 432 404 140 42 -Primario
$PgEmail.Controls.Add($BtnInstalarEmail)
$Form.Controls.Add($PgEmail)

# ---------------------------------------------------------------- página: painel

$PgPainel = Nova-Pagina
$BtnAbrir = Novo-Botao 'Abrir o Arandu' 28 24 544 58 -Primario
$BtnAbrir.Font = $FonteSubtitulo
$PgPainel.Controls.Add($BtnAbrir)
$BtnLigar     = Novo-Botao 'Ligar'              28 100 266 46
$BtnBackup    = Novo-Botao 'Fazer backup agora' 306 100 266 46
$BtnRestaurar = Novo-Botao 'Restaurar backup'   28 156 266 46
$BtnSenha     = Novo-Botao 'Redefinir senha'    306 156 266 46
$BtnAtualizar = Novo-Botao 'Atualizar sistema'  28 212 266 46
$BtnEmail     = Novo-Botao 'E-mail do sistema'  306 212 266 46
# O texto troca conforme o estado (Atualizar-Status), como o Ligar/Desligar.
$BtnRede      = Novo-Botao 'Usar em outros computadores' 28 268 544 46
foreach ($b in @($BtnLigar, $BtnBackup, $BtnRestaurar, $BtnSenha, $BtnAtualizar, $BtnEmail, $BtnRede)) { $PgPainel.Controls.Add($b) }
$LblInfo = Novo-Rotulo '' 28 330 544 86 $FontePequena $Cores.Cinza
$PgPainel.Controls.Add($LblInfo)
$LnkPasta = Novo-Link 'Abrir a pasta de backups' 28 424
$LnkRelatorio = Novo-Link 'Gerar relatório de erro' 400 424
$PgPainel.Controls.Add($LnkPasta)
$PgPainel.Controls.Add($LnkRelatorio)
$Form.Controls.Add($PgPainel)

# ---------------------------------------------------------------- página: progresso

$PgProgresso = Nova-Pagina
$LblEtapa = Novo-Rotulo '' 28 26 544 52 $FonteSubtitulo $Cores.VinhoEscuro
$PgProgresso.Controls.Add($LblEtapa)
$Barra = New-Object Windows.Forms.ProgressBar
$Barra.SetBounds(28, 84, 544, 22)
$Barra.MarqueeAnimationSpeed = 30
$PgProgresso.Controls.Add($Barra)
$LblDetalhe = Novo-Rotulo '' 28 118 544 196 $Fonte $Cores.Carvao
$PgProgresso.Controls.Add($LblDetalhe)
$LnkDetalhes = Novo-Link 'Ver detalhes técnicos' 28 326
$PgProgresso.Controls.Add($LnkDetalhes)
$TxtLog = New-Object Windows.Forms.TextBox
# Ocupa o lugar do texto de detalhe quando aberto.
$TxtLog.SetBounds(28, 118, 544, 196)
$TxtLog.Multiline = $true
$TxtLog.ReadOnly = $true
$TxtLog.ScrollBars = 'Vertical'
$TxtLog.Font = New-Object Drawing.Font('Consolas', 8.5)
$TxtLog.BackColor = $Cores.Branco
$TxtLog.Visible = $false
$PgProgresso.Controls.Add($TxtLog)
$BtnFimSecundario = Novo-Botao '' 244 404 160 42
$BtnFimPrimario = Novo-Botao '' 412 404 160 42 -Primario
$LnkRelatorioErro = Novo-Link 'Gerar relatório de erro' 28 418
foreach ($ctl in @($BtnFimSecundario, $BtnFimPrimario, $LnkRelatorioErro)) { $ctl.Visible = $false; $PgProgresso.Controls.Add($ctl) }
$Form.Controls.Add($PgProgresso)

function Mostrar($pagina) {
    foreach ($p in @($PgInstalar, $PgEmail, $PgPainel, $PgProgresso)) { $p.Visible = ($p -eq $pagina) }
}

# ================================================================ utilidades

function Bombear {
    [Windows.Forms.Application]::DoEvents()
    if ($script:Encerrar) { [Environment]::Exit(0) }
}

function Pausa([double]$segundos) {
    $fim = (Get-Date).AddSeconds($segundos)
    while ((Get-Date) -lt $fim) { Bombear; Start-Sleep -Milliseconds 100 }
}

function Log([string]$texto) {
    if ($null -eq $texto) { return }
    $linha = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $texto"
    try { [IO.File]::AppendAllText($ArquivoLog, $linha + "`r`n", (New-Object Text.UTF8Encoding($false))) } catch { }
    $TxtLog.AppendText($texto + "`r`n")
}

function Etapa([string]$texto, [int]$pct = -1) {
    $LblEtapa.ForeColor = $Cores.VinhoEscuro
    $LblEtapa.Text = $texto
    if ($pct -lt 0) {
        $Barra.Style = 'Marquee'
    } else {
        $Barra.Style = 'Continuous'
        $Barra.Value = [Math]::Max(0, [Math]::Min(100, $pct))
    }
    Log "== $texto"
    Bombear
}

function Detalhe([string]$texto) { $LblDetalhe.Text = $texto; Bombear }

function Mensagem([string]$texto, [string]$icone = 'Information') {
    [Windows.Forms.MessageBox]::Show($Form, $texto, 'Arandu Digital', 'OK', $icone) | Out-Null
}

function Perguntar([string]$texto, [string]$icone = 'Question') {
    return ([Windows.Forms.MessageBox]::Show($Form, $texto, 'Arandu Digital', 'YesNo', $icone) -eq 'Yes')
}

# Aspas no padrão do Windows (CommandLineToArgv), para o ProcessStartInfo.
function Citar([string]$a) {
    if ($a -eq '') { return '""' }
    if ($a -notmatch '[\s"]') { return $a }
    $a = $a -replace '(\\*)"', '$1$1\"'
    $a = $a -replace '(\\+)$', '$1$1'
    return '"' + $a + '"'
}

# Roda um programa sem travar a janela. Devolve o código de saída (-1 se
# estourou o limite de tempo ou nem abriu). A saída fica em $script:UltimaSaida;
# $AoLer recebe cada linha enquanto o programa roda.
function Rodar {
    param([string]$Exe, [string[]]$Argumentos, [int]$Limite = 0, [switch]$Silencioso, [scriptblock]$AoLer)
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.Arguments = (@($Argumentos) | ForEach-Object { Citar $_ }) -join ' '
    $psi.WorkingDirectory = $Raiz
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    if (-not $Silencioso) { Log "> $(Split-Path -Leaf $Exe) $($psi.Arguments)" }
    try { $p = [Diagnostics.Process]::Start($psi) }
    catch { $script:UltimaSaida = $_.Exception.Message; if (-not $Silencioso) { Log $script:UltimaSaida }; return -1 }
    $p.StandardInput.Close()

    $saida = New-Object Text.StringBuilder
    $leituras = @{ out = $p.StandardOutput.ReadLineAsync(); err = $p.StandardError.ReadLineAsync() }
    $fluxos = @{ out = $p.StandardOutput; err = $p.StandardError }
    $inicio = Get-Date
    $estourou = $false
    while ($leituras.Count -gt 0) {
        $leu = $false
        foreach ($k in @($leituras.Keys)) {
            if ($leituras[$k].IsCompleted) {
                $linha = $leituras[$k].Result
                if ($null -eq $linha) { $leituras.Remove($k); continue }
                [void]$saida.AppendLine($linha)
                if (-not $Silencioso) { Log $linha }
                if ($AoLer) { & $AoLer $linha }
                $leituras[$k] = $fluxos[$k].ReadLineAsync()
                $leu = $true
            }
        }
        if (-not $leu) { Bombear; Start-Sleep -Milliseconds 60 }
        if (-not $estourou -and $Limite -gt 0 -and ((Get-Date) - $inicio).TotalSeconds -gt $Limite) {
            $estourou = $true
            try { $p.Kill() } catch { }
        }
    }
    $p.WaitForExit()
    $script:UltimaSaida = $saida.ToString()
    if ($estourou) { return -1 }
    return $p.ExitCode
}

function Docker-Exe {
    $cmd = Get-Command docker -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return (Join-Path $env:ProgramFiles 'Docker\Docker\resources\bin\docker.exe')
}

function Compose([string[]]$argumentos, [scriptblock]$AoLer) {
    return ((Rodar -Exe (Docker-Exe) -Argumentos (@('compose') + $argumentos) -AoLer $AoLer) -eq 0)
}

# ================================================================ .env

function Ler-Env {
    $valores = @{}
    if (Test-Path -LiteralPath $ArquivoEnv) {
        foreach ($linha in [IO.File]::ReadAllLines($ArquivoEnv)) {
            if ($linha -match '^\s*([A-Z_]+)=(.*)$') {
                # Guarda a chave antes: o próximo -match sobrescreve $Matches.
                $chave = $Matches[1]
                $valor = $Matches[2]
                if ($valor -match "^'(.*)'$") { $valor = $Matches[1] }
                $valores[$chave] = $valor
            }
        }
    }
    return $valores
}

function Gravar-Env($valores) {
    $linhas = @('# Gerado pelo painel do Arandu. Contém as senhas internas do sistema: não apague nem compartilhe.')
    foreach ($chave in $ChavesEnv) {
        $valor = [string]$valores[$chave]
        $linhas += "$chave='$($valor.Replace("'", ''))'"
    }
    # UTF-8 sem BOM: o docker compose lê o BOM como parte do nome da primeira variável.
    [IO.File]::WriteAllLines($ArquivoEnv, $linhas, (New-Object Text.UTF8Encoding($false)))
}

function Novo-Segredo([int]$bytes) {
    $buffer = New-Object byte[] $bytes
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($buffer)
    return -join ($buffer | ForEach-Object { $_.ToString('x2') })
}

function Porta-Livre([int]$porta) {
    $ocupada = Get-NetTCPConnection -LocalPort $porta -State Listen -ErrorAction SilentlyContinue
    return -not $ocupada
}

function Endereco {
    $porta = (Ler-Env)['ARANDU_PORTA']
    if ($porta -eq '80') { return 'http://localhost' }
    return "http://localhost:$porta"
}

# ---------------------------------------------------------------- acesso pela rede

function Rede-Liberada { return ((Ler-Env)['ARANDU_ENDERECO'] -eq '0.0.0.0') }

# IP deste PC na rede do clube: o da placa que tem a rota para a internet (a
# de menor custo). As placas virtuais do WSL e do Docker não têm rota padrão.
function Ip-Rede {
    try {
        $rota = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop |
                Sort-Object { $_.RouteMetric + $_.InterfaceMetric } | Select-Object -First 1
        $ip = Get-NetIPAddress -InterfaceIndex $rota.ifIndex -AddressFamily IPv4 -ErrorAction Stop |
              Where-Object { $_.IPAddress -notlike '169.254.*' } | Select-Object -First 1
        if ($ip) { return $ip.IPAddress }
    } catch { }
    return $null
}

# Endereço que os outros computadores digitam ($null = PC fora de qualquer rede).
function Endereco-Rede {
    $ip = Ip-Rede
    if (-not $ip) { return $null }
    $porta = (Ler-Env)['ARANDU_PORTA']
    if ($porta -eq '80') { return "http://$ip" }
    return "http://${ip}:$porta"
}

# Cria ($true) ou tira ($false) a regra do Firewall, via scripts\rede.ps1 como
# administrador (um pedido do UAC). Devolve $null se deu certo, ou o erro.
function Firewall-Rede([bool]$liberar) {
    $resultado = Join-Path $env:TEMP 'arandu-rede.json'
    Remove-Item -LiteralPath $resultado -Force -ErrorAction SilentlyContinue
    $argumentos = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'rede.ps1'),
                    '-Porta', (Ler-Env)['ARANDU_PORTA'], '-Resultado', $resultado)
    if (-not $liberar) { $argumentos += '-Fechar' }
    try {
        $p = Start-Process -FilePath 'powershell.exe' -ArgumentList ((@($argumentos) | ForEach-Object { Citar $_ }) -join ' ') `
                -Verb RunAs -WindowStyle Hidden -PassThru -ErrorAction Stop
    } catch {
        Log "Firewall: sem permissão de administrador ($($_.Exception.Message))."
        return 'Sem a permissão de administrador não dá para mexer no Firewall do Windows. Clique em Tentar de novo e, quando o Windows perguntar, clique em Sim.'
    }
    while (-not $p.HasExited) { Bombear; Start-Sleep -Milliseconds 200 }
    if (-not (Test-Path -LiteralPath $resultado)) { return 'A configuração do Firewall foi interrompida. Clique em Tentar de novo.' }
    $texto = [IO.File]::ReadAllText($resultado)
    Remove-Item -LiteralPath $resultado -Force -ErrorAction SilentlyContinue
    Log "rede.ps1: $texto"
    $r = $texto | ConvertFrom-Json
    if ($r.erro) { return "O Firewall do Windows recusou a mudança: $($r.erro)" }
    return $null
}

function Email-Valido([string]$email) { return ($email -match '^[^@\s]+@[^@\s]+\.[^@\s]+$') }

function Validar-Senha([string]$senha, [string]$repetida) {
    if ($senha.Length -lt 8) { return 'A senha precisa ter pelo menos 8 caracteres.' }
    if ($senha.Contains("'")) { return "Não use aspas simples (') na senha." }
    if ($senha -cne $repetida) { return 'As duas senhas não são iguais.' }
    return $null
}

# Confere o formato antes de ir à internet. A senha chega sem espaços: o
# Google mostra a senha de app em 4 grupos de 4 letras.
function Validar-ContaEmail([string]$usuario, [string]$senha) {
    if (-not (Email-Valido $usuario)) { return 'Digite o endereço completo da conta Gmail (por exemplo, clube@gmail.com).' }
    if (-not $senha) { return 'Cole a senha de app criada no Google.' }
    if ($senha.Length -ne 16) {
        return "A senha de app tem 16 letras (a que você digitou tem $($senha.Length)). A senha normal do Gmail não funciona aqui."
    }
    return $null
}

# Espera uma Task do .NET sem travar a janela e devolve o resultado dela.
function Esperar-Tarefa($tarefa, [int]$segundos = 20) {
    $limite = (Get-Date).AddSeconds($segundos)
    while (-not $tarefa.IsCompleted) {
        if ((Get-Date) -gt $limite) { throw "sem resposta em $segundos s" }
        Bombear
        Start-Sleep -Milliseconds 50
    }
    if ($tarefa.IsFaulted) { throw $tarefa.Exception.InnerException }
    return $tarefa.Result
}

# Confere a conta pelo mesmo caminho do backend (smtp.gmail.com:587, STARTTLS,
# AUTH LOGIN) e manda um e-mail de teste da conta para ela mesma. A conversa
# SMTP é feita à mão porque o SmtpClient do .NET ignora a recusa do login (o
# Gmail responde 535 e fecha a conexão) e só diz "conexão fechada": não daria
# para separar senha errada de internet fora do ar.
# Devolve $null se deu certo, ou o texto do erro para a tela.
function Testar-Email([string]$usuario, [string]$senha) {
    Log "Testando o envio de e-mail por $usuario (smtp.gmail.com:587)."
    $servidor = 'smtp.gmail.com'
    $tcp = New-Object Net.Sockets.TcpClient
    $script:LeitorSmtp = $null
    $script:EscritorSmtp = $null
    # Manda uma linha (se houver) e lê a resposta, que pode ter várias linhas ("250-...").
    function Smtp([string]$linha) {
        if ($linha) { $script:EscritorSmtp.Write($linha + "`r`n") }
        $texto = @()
        do {
            $l = Esperar-Tarefa $script:LeitorSmtp.ReadLineAsync()
            if ($null -eq $l) { throw 'o servidor fechou a conexão' }
            $texto += $l
        } while ($l -match '^\d{3}-')
        if ($l -notmatch '^\d{3}') { throw "resposta inesperada: $l" }
        return @{ Codigo = [int]$l.Substring(0, 3); Texto = ($texto -join ' ') }
    }
    function Abrir-Fluxo($fluxo) {
        $utf8 = New-Object Text.UTF8Encoding($false)
        $script:LeitorSmtp = New-Object IO.StreamReader($fluxo, $utf8)
        $script:EscritorSmtp = New-Object IO.StreamWriter($fluxo, $utf8)
        $script:EscritorSmtp.AutoFlush = $true
    }
    function B64([string]$s) { return [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)) }

    $etapa = 'conexão'
    try {
        Esperar-Tarefa $tcp.ConnectAsync($servidor, 587) | Out-Null
        Abrir-Fluxo $tcp.GetStream()
        $r = Smtp ''
        if ($r.Codigo -eq 220) { $r = Smtp 'EHLO arandu' }
        if ($r.Codigo -eq 250) { $r = Smtp 'STARTTLS' }
        if ($r.Codigo -ne 220) { throw $r.Texto }
        $ssl = New-Object Net.Security.SslStream($tcp.GetStream())
        Esperar-Tarefa $ssl.AuthenticateAsClientAsync($servidor) | Out-Null
        Abrir-Fluxo $ssl
        $r = Smtp 'EHLO arandu'
        if ($r.Codigo -ne 250) { throw $r.Texto }

        $etapa = 'login'
        $r = Smtp ('AUTH LOGIN ' + (B64 $usuario))
        if ($r.Codigo -eq 334) { $r = Smtp (B64 $senha) }
        if ($r.Codigo -ne 235) {
            Log "Teste de e-mail: login recusado: $($r.Texto)"
            # 534 5.7.9 = senha normal numa conta com verificação em duas etapas.
            if ($r.Texto -match '5\.7\.9') { return 'Essa é a senha normal da conta. O Google exige uma senha de app: crie uma no link acima.' }
            return ('O Google recusou a conta ou a senha de app. Confira o endereço e cole a senha de app de novo; ' +
                    'se não der, crie uma senha de app nova.')
        }

        $etapa = 'envio'
        $corpo = ("Este e-mail foi enviado pelo painel do Arandu Digital para conferir a senha de app.`r`n`r`n" +
                  "Deu certo: os avisos do sistema vão sair por esta conta. Não é preciso responder.`r`n")
        $data = (Get-Date).ToUniversalTime().ToString('ddd, dd MMM yyyy HH:mm:ss +0000', [Globalization.CultureInfo]::InvariantCulture)
        $mensagem = @("From: Arandu Digital <$usuario>", "To: <$usuario>", 'Subject: Arandu Digital: e-mail de teste',
                      "Date: $data", 'MIME-Version: 1.0', 'Content-Type: text/plain; charset=UTF-8',
                      'Content-Transfer-Encoding: base64', '') +
                    @([Regex]::Split((B64 $corpo), '(.{76})') | Where-Object { $_ })
        foreach ($comando in @("MAIL FROM:<$usuario>", "RCPT TO:<$usuario>")) {
            $r = Smtp $comando
            if ($r.Codigo -ne 250) { throw $r.Texto }
        }
        $r = Smtp 'DATA'
        if ($r.Codigo -ne 354) { throw $r.Texto }
        $r = Smtp (($mensagem -join "`r`n") + "`r`n.")
        if ($r.Codigo -ne 250) { throw $r.Texto }
        try { Smtp 'QUIT' | Out-Null } catch { }
        Log 'Teste de e-mail: enviado.'
        return $null
    } catch {
        $textos = @()
        for ($e = $_.Exception; $e; $e = $e.InnerException) { $textos += $e.Message }
        Log "Teste de e-mail falhou ($etapa): $($textos -join ' | ')"
        if ($etapa -eq 'envio') { return "O Google aceitou a senha, mas não deixou mandar o e-mail de teste: $($textos[0])" }
        return 'Não consegui falar com o Gmail (smtp.gmail.com, porta 587). Verifique a internet e tente de novo.'
    } finally {
        $tcp.Close()
    }
}

# ================================================================ docker

function Docker-Instalado {
    return ((Test-Path -LiteralPath $DockerDesktopExe) -or [bool](Get-Command docker -ErrorAction SilentlyContinue))
}

function Docker-Respondendo {
    return ((Rodar -Exe (Docker-Exe) -Argumentos @('info') -Limite 20 -Silencioso) -eq 0)
}

# O Docker foi instalado e o PC ainda não reiniciou desde então.
function Reinicio-Pendente {
    if (-not (Test-Path -LiteralPath $MarcaReinicio)) { return $false }
    $ligou = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
    if ((Get-Item -LiteralPath $MarcaReinicio).LastWriteTime -lt $ligou) {
        Remove-Item -LiteralPath $MarcaReinicio -Force -ErrorAction SilentlyContinue
        return $false
    }
    return $true
}

function Baixar([string]$url, [string]$destino, [string]$rotulo, [int]$pctIni, [int]$pctFim) {
    $total = [long]0
    try {
        $req = [Net.HttpWebRequest]::Create($url)
        $req.Method = 'HEAD'
        $req.AllowAutoRedirect = $true
        $req.Timeout = 20000
        $resp = $req.GetResponse()
        $total = $resp.ContentLength
        $resp.Close()
    } catch { Log "HEAD falhou: $($_.Exception.Message)" }

    # Já baixado numa tentativa anterior.
    if ($total -gt 0 -and (Test-Path -LiteralPath $destino) -and (Get-Item -LiteralPath $destino).Length -eq $total) {
        Etapa "$rotulo (já baixado)" $pctFim
        return
    }

    $parcial = "$destino.parcial"
    Remove-Item -LiteralPath $parcial -Force -ErrorAction SilentlyContinue
    $wc = New-Object Net.WebClient
    $wc.DownloadFileAsync([Uri]$url, $parcial)
    Etapa $rotulo $pctIni
    $ultimo = Get-Date
    while ($wc.IsBusy) {
        Bombear
        Start-Sleep -Milliseconds 150
        if ($total -gt 0 -and ((Get-Date) - $ultimo).TotalMilliseconds -gt 700 -and (Test-Path -LiteralPath $parcial)) {
            $ultimo = Get-Date
            $feito = (New-Object IO.FileInfo($parcial)).Length
            $pct = $pctIni + [int](($pctFim - $pctIni) * $feito / $total)
            $LblEtapa.Text = '{0} ({1:N0} de {2:N0} MB)' -f $rotulo, ($feito / 1MB), ($total / 1MB)
            $Barra.Style = 'Continuous'
            $Barra.Value = [Math]::Max(0, [Math]::Min(100, $pct))
        }
    }
    $tamanho = 0
    if (Test-Path -LiteralPath $parcial) { $tamanho = (Get-Item -LiteralPath $parcial).Length }
    if ($tamanho -eq 0 -or ($total -gt 0 -and $tamanho -ne $total)) {
        Remove-Item -LiteralPath $parcial -Force -ErrorAction SilentlyContinue
        throw "O download não terminou ($rotulo). Verifique a internet e clique em Tentar de novo."
    }
    Move-Item -LiteralPath $parcial -Destination $destino -Force
}

function Instalar-Docker {
    $so = [Environment]::OSVersion.Version
    if (-not [Environment]::Is64BitOperatingSystem) {
        throw 'Este Windows é de 32 bits. O Arandu precisa de um Windows 10 ou 11 de 64 bits.'
    }
    if ($so.Build -lt 19045) {
        throw "Este Windows está desatualizado (versão $($so.Build)). O Docker precisa do Windows 10 22H2 ou do Windows 11. Rode o Windows Update e tente de novo."
    }
    $livre = (Get-PSDrive -Name ($env:SystemDrive.TrimEnd(':'))).Free
    if ($livre -lt 15GB) {
        throw ('Pouco espaço livre no disco ({0:N0} GB). O Arandu precisa de pelo menos 15 GB livres.' -f ($livre / 1GB))
    }

    $instalar = Perguntar ("O Arandu precisa do Docker Desktop, um programa gratuito que roda o sistema neste computador.`n`n" +
        "Vamos baixar (cerca de 600 MB) e instalar sozinhos. O Windows vai pedir permissão de administrador uma vez e, no final, o computador precisa reiniciar.`n`n" +
        "O Docker Desktop é gratuito para uso pessoal, educacional e de entidades sem fins lucrativos. Ao continuar, você aceita os termos de uso do Docker (docker.com/legal).`n`n" +
        'Instalar agora?')
    if (-not $instalar) { throw 'Instalação do Docker cancelada. Quando quiser continuar, clique em Tentar de novo.' }

    Etapa 'Conferindo o computador' 2
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $hipervisor = (Get-CimInstance Win32_ComputerSystem).HypervisorPresent
    Log "CPU: $($cpu.Name); virtualização na BIOS: $($cpu.VirtualizationFirmwareEnabled); hipervisor: $hipervisor"
    if (-not $hipervisor -and -not $cpu.VirtualizationFirmwareEnabled) {
        $seguir = Perguntar ("Parece que a virtualização está desligada neste computador. Sem ela o Docker não funciona.`n`n" +
            "Ela se liga na BIOS/UEFI (procure por 'Virtualization', 'Intel VT-x', 'AMD-V' ou 'SVM'). Veja o manual, seção Problemas.`n`n" +
            'Quer continuar a instalação mesmo assim?') 'Warning'
        if (-not $seguir) { throw 'Instalação pausada até a virtualização ser ligada na BIOS. Depois, clique em Tentar de novo.' }
    }

    $pasta = Join-Path $env:TEMP 'arandu-instalacao'
    New-Item -ItemType Directory -Force -Path $pasta | Out-Null
    $arm = ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64')
    $arq = if ($arm) { 'arm64' } else { 'amd64' }
    $instalador = Join-Path $pasta 'DockerDesktopInstaller.exe'
    Baixar "https://desktop.docker.com/win/main/$arq/Docker%20Desktop%20Installer.exe" $instalador 'Baixando o Docker Desktop' 5 75

    # WSL novo (o da Store/GitHub) responde a --version; o antigo do Windows não.
    $msiWsl = ''
    $wslExe = Join-Path $env:windir 'System32\wsl.exe'
    $temWsl = (Test-Path -LiteralPath $wslExe) -and ((Rodar -Exe $wslExe -Argumentos @('--version') -Limite 30 -Silencioso) -eq 0)
    Log "WSL atualizado: $temWsl"
    if (-not $temWsl) {
        Etapa 'Procurando a versão mais recente do WSL' 76
        try {
            $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/microsoft/WSL/releases/latest' -UseBasicParsing -TimeoutSec 30
            $sufixo = if ($arm) { '*arm64.msi' } else { '*x64.msi' }
            $ativo = $rel.assets | Where-Object { $_.name -like $sufixo } | Select-Object -First 1
        } catch { $ativo = $null }
        if (-not $ativo) { throw 'Não consegui encontrar o instalador do WSL. Verifique a internet e clique em Tentar de novo.' }
        $msiWsl = Join-Path $pasta $ativo.name
        Baixar $ativo.browser_download_url $msiWsl 'Baixando o WSL' 77 88
    }

    Etapa 'Instalando o Docker Desktop' -1
    Detalhe ("Quando o Windows perguntar se permite fazer alterações, clique em Sim.`n`n" +
             'A instalação leva de 3 a 10 minutos. Pode continuar usando o computador.')
    $resultado = Join-Path $pasta 'resultado.json'
    Remove-Item -LiteralPath $resultado -Force -ErrorAction SilentlyContinue
    $usuario = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $argumentos = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'instalar-docker.ps1'),
                    '-Docker', $instalador, '-Wsl', $msiWsl, '-Usuario', $usuario, '-Resultado', $resultado)
    try {
        $p = Start-Process -FilePath 'powershell.exe' -ArgumentList ((@($argumentos) | ForEach-Object { Citar $_ }) -join ' ') `
                -Verb RunAs -WindowStyle Hidden -PassThru -ErrorAction Stop
    } catch {
        throw 'Sem a permissão de administrador não dá para instalar o Docker. Clique em Tentar de novo e, quando o Windows perguntar, clique em Sim.'
    }
    while (-not $p.HasExited) { Bombear; Start-Sleep -Milliseconds 200 }

    if (-not (Test-Path -LiteralPath $resultado)) { throw 'A instalação do Docker foi interrompida. Clique em Tentar de novo.' }
    $r = [IO.File]::ReadAllText($resultado) | ConvertFrom-Json
    Log "instalar-docker: $([IO.File]::ReadAllText($resultado))"
    if ($r.erro) { throw "A instalação do Docker falhou: $($r.erro)" }
    if (@('0', '3010') -notcontains [string]$r.docker) {
        throw "O instalador do Docker terminou com erro (código $($r.docker)). Clique em Tentar de novo; se continuar, gere o relatório de erro."
    }

    # Depois do reinício a janela abre sozinha e termina a instalação.
    [IO.File]::WriteAllText($MarcaReinicio, (Get-Date -Format o))
    $runOnce = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce'
    New-Item -Path $runOnce -Force -ErrorAction SilentlyContinue | Out-Null
    Set-ItemProperty -Path $runOnce -Name 'AranduDigital' -Value "`"$Bat`""
    foreach ($baixado in @($instalador, $msiWsl)) {
        if ($baixado) { Remove-Item -LiteralPath $baixado -Force -ErrorAction SilentlyContinue }
    }
}

# $true = Docker pronto; $false = falta reiniciar o PC.
function Garantir-Docker {
    if (-not (Docker-Instalado)) { Instalar-Docker; return $false }
    if (Reinicio-Pendente) { return $false }
    if (Docker-Respondendo) { return $true }

    Etapa 'Ligando o Docker Desktop' -1
    Detalhe 'Pode levar alguns minutos, principalmente na primeira vez. Se aparecer uma janela de boas-vindas do Docker, pode fechá-la no X.'
    if (Test-Path -LiteralPath $DockerDesktopExe) { Start-Process -FilePath $DockerDesktopExe }
    $fim = (Get-Date).AddMinutes(6)
    while ((Get-Date) -lt $fim) {
        if (Docker-Respondendo) { Detalhe ''; return $true }
        Pausa 3
    }
    throw ('O Docker Desktop não ficou pronto em 6 minutos. Veja se a janela dele está pedindo alguma coisa ' +
           '(aceitar termos, atualizar o WSL) e clique em Tentar de novo.')
}

# Na primeira subida o compose baixa ~1 GB. Conta as camadas das imagens
# ("Pull complete") para a barra andar de verdade.
$script:Camadas = @{}
$AoLerCompose = {
    param($linha)
    if ($linha -match '^\s*([0-9a-f]{12})\s+(.+?)\s*$') {
        $id = $Matches[1]
        $estado = $Matches[2]
        if (-not $script:Camadas.ContainsKey($id)) { $script:Camadas[$id] = $false }
        if ($estado -match 'Pull complete|Already exists') { $script:Camadas[$id] = $true }
        $total = $script:Camadas.Count
        $prontas = @($script:Camadas.Values | Where-Object { $_ }).Count
        if ($total -gt 0) {
            $Barra.Style = 'Continuous'
            $Barra.Value = [Math]::Max($Barra.Value, [Math]::Min(60, 15 + [int](45 * $prontas / $total)))
            $LblEtapa.Text = "Baixando o sistema ($prontas de $total partes)"
        }
    }
}

function Esperar-Sistema([int]$pctIni = 60, [int]$pctFim = 90) {
    $porta = (Ler-Env)['ARANDU_PORTA']
    $url = "http://127.0.0.1:$porta/api/v3/api-docs"
    $tentativas = 160
    for ($i = 0; $i -lt $tentativas; $i++) {
        if (Sistema-No-Ar $url) { return $true }
        $Barra.Style = 'Continuous'
        $Barra.Value = [Math]::Min($pctFim, $pctIni + [int](($pctFim - $pctIni) * $i / 60))
        Pausa 3
    }
    return $false
}

function Sistema-No-Ar([string]$url) {
    if (-not $url) {
        $porta = (Ler-Env)['ARANDU_PORTA']
        if (-not $porta) { return $false }
        $url = "http://127.0.0.1:$porta/api/v3/api-docs"
    }
    try { return ((Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 3).StatusCode -eq 200) }
    catch { return $false }
}

# Confere que o admin consegue entrar e tira a senha dele do .env. Roda em
# todo Ligar enquanto houver senha no .env, então se a primeira subida falhar
# no meio, a próxima termina o serviço.
function Finalizar-Admin {
    $valores = Ler-Env
    if (-not $valores['ADMIN_SENHA']) { return $true }

    $porta = $valores['ARANDU_PORTA']
    $corpo = @{ email = $valores['ADMIN_EMAIL']; senha = $valores['ADMIN_SENHA'] } | ConvertTo-Json
    $entrou = $false
    try {
        Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$porta/api/usuarios/login" `
            -ContentType 'application/json; charset=utf-8' `
            -Body ([Text.Encoding]::UTF8.GetBytes($corpo)) -TimeoutSec 15 | Out-Null
        $entrou = $true
    } catch { Log "Teste de login falhou: $($_.Exception.Message)" }

    # A senha só serve para a primeira subida; não fica guardada em texto puro.
    $valores['ADMIN_SENHA'] = ''
    $valores['ADMIN_REDEFINIR'] = ''
    Gravar-Env $valores
    Compose @('up', '-d') | Out-Null
    Esperar-Sistema 93 96 | Out-Null
    return $entrou
}

# O Docker Desktop vem instalado com "iniciar ao entrar no Windows" desligado.
# Um atalho na pasta Inicializar não depende disso: com o Docker de pé, os
# containers (restart: unless-stopped) voltam sozinhos e o Arandu religa com o PC.
function Garantir-InicioAutomatico {
    if (-not (Test-Path -LiteralPath $DockerDesktopExe)) { return $false }
    $atalho = Join-Path ([Environment]::GetFolderPath('Startup')) 'Docker Desktop (Arandu).lnk'
    if (Test-Path -LiteralPath $atalho) { return $true }
    try {
        $shell = New-Object -ComObject WScript.Shell
        $lnk = $shell.CreateShortcut($atalho)
        $lnk.TargetPath = $DockerDesktopExe
        $lnk.WindowStyle = 7   # minimizado
        $lnk.Description = 'Liga o Docker Desktop para o Arandu Digital funcionar'
        $lnk.Save()
        return $true
    } catch { return $false }
}

# "Arandu Digital" abre o sistema no navegador; "Painel Arandu" abre esta janela.
function Criar-Atalhos {
    $area = [Environment]::GetFolderPath('Desktop')
    $ok = $true
    try {
        # .url é lido como ANSI: em UTF-8 o "ç" do caminho do ícone quebra.
        $conteudo = "[InternetShortcut]`r`nURL=$(Endereco)`r`nIconFile=$Icone`r`nIconIndex=0`r`n"
        [IO.File]::WriteAllText((Join-Path $area 'Arandu Digital.url'), $conteudo, [Text.Encoding]::Default)
    } catch { $ok = $false }
    try {
        $shell = New-Object -ComObject WScript.Shell
        $lnk = $shell.CreateShortcut((Join-Path $area 'Painel Arandu.lnk'))
        $lnk.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $lnk.Arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$PSCommandPath`""
        $lnk.WorkingDirectory = $Raiz
        $lnk.WindowStyle = 7
        $lnk.IconLocation = "$Icone,0"
        $lnk.Description = 'Ligar, desligar, backup e configurações do Arandu Digital'
        $lnk.Save()
    } catch { $ok = $false }
    return $ok
}

function Backup-Agora([string]$prefixo) {
    $nome = "arandu-$prefixo-$(Get-Date -Format 'yyyy-MM-dd_HH-mm').sql"
    # MYSQL_PWD evita o -p"..." e as aspas aninhadas.
    $comando = "MYSQL_PWD=`$MYSQL_ROOT_PASSWORD mysqldump -uroot --single-transaction --add-drop-database --databases clube_tamoios > /backups/$nome.tmp && mv /backups/$nome.tmp /backups/$nome"
    if (-not (Compose @('exec', '-T', 'mysql', 'sh', '-c', $comando))) { return $null }
    return (Join-Path $PastaBackups $nome)
}

function Abrir-Navegador { Start-Process (Endereco) }

# ================================================================ ações

function Acao-Ligar {
    $valores = Ler-Env
    $primeiraVez = [bool]$valores['ADMIN_SENHA']

    Etapa 'Verificando o Docker Desktop' 3
    if (-not (Garantir-Docker)) { return '__REINICIAR__' }

    Etapa 'Preparando o banco de dados' 10
    Detalhe ''
    New-Item -ItemType Directory -Force -Path $PastaBackups, $PastaBanco | Out-Null
    $schema = Join-Path $PastaBanco '01_schema.sql'
    if (-not (Test-Path -LiteralPath $schema)) {
        try { Invoke-WebRequest -Uri $UrlSchema -OutFile $schema -UseBasicParsing -TimeoutSec 60 }
        catch { Log 'Schema não baixado; o backend cria as tabelas sozinho.' }
    }

    Etapa 'Ligando os componentes' 15
    if ($primeiraVez) { Detalhe 'Na primeira vez o sistema baixa cerca de 1 GB. Pode levar de 5 a 20 minutos, dependendo da internet.' }
    else { Detalhe 'Isso costuma levar menos de um minuto.' }
    $script:Camadas = @{}
    if (-not (Compose @('up', '-d') $AoLerCompose)) {
        throw 'Não consegui ligar o sistema. Verifique a internet e clique em Tentar de novo. Se continuar, gere o relatório de erro e envie para a equipe.'
    }

    Etapa 'Esperando o sistema ficar pronto' 60
    if ($primeiraVez) { Detalhe 'Na primeira vez o sistema monta o banco de dados. Leva uns 2 minutos.' }
    if (-not (Esperar-Sistema 60 92)) {
        throw 'O sistema não respondeu a tempo. Clique em Tentar de novo. Se continuar, gere o relatório de erro e envie para a equipe.'
    }

    $loginOk = $true
    if ($primeiraVez) {
        Etapa 'Testando o acesso do Diretor' 93
        $loginOk = Finalizar-Admin
    }

    Etapa 'Criando atalhos' 97
    $inicio = Garantir-InicioAutomatico
    $atalhos = Criar-Atalhos
    Etapa 'Pronto' 100

    $script:AbrirNoFim = $true
    $avisos = @()
    if (-not $loginOk) { $avisos += 'Não consegui confirmar o login do Diretor. Se não conseguir entrar, use "Redefinir senha" no painel.' }
    if (-not $inicio) { $avisos += 'Não consegui configurar o início automático: depois de ligar o computador, abra o Painel Arandu e clique em Ligar.' }
    if (-not $atalhos) { $avisos += "Não consegui criar os atalhos na Área de Trabalho. O endereço é $(Endereco)." }

    if ($primeiraVez) {
        $script:TituloFim = 'Instalação concluída!'
        Abrir-Navegador
        $texto = "O Arandu abriu no navegador: entre com $($valores['ADMIN_EMAIL']) e a senha que você criou.`n`n" +
                 "Na Área de Trabalho ficaram os atalhos 'Arandu Digital' (abre o sistema) e 'Painel Arandu' (esta janela). " +
                 "O Arandu liga sozinho junto com o computador."
        if (-not $valores['EMAIL_SENHA']) {
            $avisos += 'O envio de e-mails ficou desligado. Para ligar, clique em "E-mail do sistema" no painel.'
        }
    } else {
        $texto = "O Arandu está ligado em $(Endereco)."
        if (Rede-Liberada) {
            $rede = Endereco-Rede
            if ($rede) { $texto += "`n`nNos outros computadores da rede, o endereço é $rede" }
        }
    }
    if ($avisos) { $texto += "`n`n" + ($avisos -join "`n") }
    return $texto
}

function Acao-Desligar {
    Etapa 'Desligando o Arandu' -1
    if (-not (Docker-Respondendo)) { return 'O Arandu já estava desligado.' }
    if (-not (Compose @('stop'))) { throw 'Não consegui desligar o sistema.' }
    return "Arandu desligado.`n`nEle não liga sozinho com o computador enquanto estiver desligado por aqui: para voltar, clique em Ligar."
}

function Acao-Backup {
    Etapa 'Fazendo backup' -1
    if (-not (Garantir-Docker)) { return '__REINICIAR__' }
    $arquivo = Backup-Agora 'manual'
    if (-not $arquivo) { throw 'O backup falhou. O Arandu está ligado? Clique em Ligar e tente de novo.' }
    Start-Process explorer.exe -ArgumentList "/select,`"$arquivo`""
    return "Backup salvo em:`n$arquivo`n`nDica: copie esse arquivo para um pendrive ou para o Google Drive de vez em quando."
}

function Acao-Restaurar($alvo) {
    Etapa 'Restaurando backup' 10
    if (-not (Garantir-Docker)) { return '__REINICIAR__' }

    Etapa 'Guardando uma cópia dos dados atuais' 25
    $seguranca = Backup-Agora 'antes-de-restaurar'
    if (-not $seguranca) { throw 'Não consegui fazer o backup de segurança, então nada foi alterado. O Arandu está ligado?' }

    Etapa "Restaurando $($alvo.Name)" -1
    Compose @('stop', 'backend') | Out-Null
    $ok = Compose @('exec', '-T', 'mysql', 'sh', '-c', "MYSQL_PWD=`$MYSQL_ROOT_PASSWORD mysql -uroot < /backups/$($alvo.Name)")
    # O backend guarda listas no Redis por 30 min: sem limpar, a tela continua
    # mostrando os dados de antes da restauração.
    Compose @('exec', '-T', 'redis', 'redis-cli', 'FLUSHALL') | Out-Null
    Compose @('start', 'backend') | Out-Null
    if (-not $ok) { throw "A restauração falhou. Os dados de antes estão guardados em $seguranca." }

    Etapa 'Esperando o sistema voltar' 60
    if (-not (Esperar-Sistema 60 95)) { throw 'Os dados foram restaurados, mas o sistema demorou para responder. Clique em Ligar.' }
    return "Dados restaurados de $($alvo.Name).`n`nOs dados de antes foram guardados em:`n$seguranca"
}

function Acao-Atualizar {
    Etapa 'Atualizando' 5
    if (-not (Garantir-Docker)) { return '__REINICIAR__' }
    Etapa 'Fazendo backup antes de atualizar' 10
    $arquivo = Backup-Agora 'antes-de-atualizar'
    if (-not $arquivo) { Log 'Backup antes de atualizar não foi feito (sistema desligado?).' }

    Etapa 'Baixando a versão mais recente' 15
    $script:Camadas = @{}
    if (-not (Compose @('pull') $AoLerCompose)) { throw 'Não consegui baixar a atualização. Verifique a internet e tente de novo.' }
    Etapa 'Religando' 60
    if (-not (Compose @('up', '-d'))) { throw 'Não consegui religar o sistema depois da atualização.' }
    Rodar -Exe (Docker-Exe) -Argumentos @('image', 'prune', '-f') -Silencioso | Out-Null
    if (-not (Esperar-Sistema 65 98)) { throw 'O sistema não respondeu depois da atualização. Gere o relatório de erro e envie para a equipe.' }
    $script:AbrirNoFim = $true
    $texto = "Arandu atualizado e ligado em $(Endereco)."
    if ($arquivo) { $texto += "`n`nBackup feito antes da atualização:`n$arquivo" }
    return $texto
}

function Acao-AplicarEnv([string]$mensagem) {
    Etapa 'Aplicando' 10
    if (-not (Garantir-Docker)) { return '__REINICIAR__' }
    if (-not (Compose @('up', '-d'))) { throw 'Não consegui aplicar a mudança. Clique em Tentar de novo.' }
    Etapa 'Esperando o sistema voltar' 40
    if (-not (Esperar-Sistema 40 90)) { throw 'O sistema não respondeu. Clique em Tentar de novo.' }
    $loginOk = Finalizar-Admin
    if (-not $loginOk) { throw 'A senha foi aplicada, mas não consegui confirmar o login. Tente entrar no sistema; se não der, gere o relatório de erro.' }
    return $mensagem
}

# Liberar: primeiro o Firewall (se o UAC for recusado, nada muda), depois o
# frontend passa a escutar em todas as placas de rede. Fechar: o contrário,
# e se o UAC for recusado já está fechado, porque o Docker só escuta em 127.0.0.1.
function Acao-Rede([bool]$liberar) {
    Etapa 'Verificando o Docker Desktop' 5
    if (-not (Garantir-Docker)) { return '__REINICIAR__' }
    $aviso = "Quando o Windows perguntar se permite fazer alterações, clique em Sim.`n`n" +
             'É a permissão para mexer no Firewall do Windows, a proteção que decide quais computadores podem entrar neste.'
    if ($liberar) {
        Etapa 'Abrindo a porta do Arandu no Firewall do Windows' 15
        Detalhe $aviso
        $erro = Firewall-Rede $true
        if ($erro) { throw $erro }
        Detalhe ''
    }

    Etapa 'Aplicando' 30
    $valores = Ler-Env
    $valores['ARANDU_ENDERECO'] = $(if ($liberar) { '0.0.0.0' } else { '127.0.0.1' })
    Gravar-Env $valores
    # Com a porta em 0.0.0.0, o wslrelay (encaminhamento de portas do WSL)
    # também segura 127.0.0.1:porta e demora uns segundos para soltar depois
    # que o container antigo sai. Ao fechar, o Docker pede justo esse endereço
    # e recusa ("ports are not available"): espera a porta soltar e tenta de novo.
    $porta = [int]$valores['ARANDU_PORTA']
    $subiu = Compose @('up', '-d')
    for ($tentativa = 1; -not $subiu -and $tentativa -le 3 -and $script:UltimaSaida -match 'ports are not available'; $tentativa++) {
        for ($i = 0; $i -lt 20 -and -not (Porta-Livre $porta); $i++) { Pausa 1 }
        Log "Porta $porta liberada; tentativa $($tentativa + 1)."
        $subiu = Compose @('up', '-d')
    }
    if (-not $subiu) { throw 'Não consegui aplicar a mudança. Clique em Tentar de novo.' }
    Etapa 'Esperando o sistema voltar' 45
    if (-not (Esperar-Sistema 45 85)) { throw 'O sistema não respondeu. Clique em Tentar de novo.' }

    if (-not $liberar) {
        Etapa 'Fechando a porta do Arandu no Firewall do Windows' 90
        Detalhe $aviso
        $erro = Firewall-Rede $false
        $texto = "Acesso pela rede fechado. O Arandu continua funcionando neste computador, em $(Endereco)."
        if ($erro) {
            Log "Regra do Firewall não removida: $erro"
            $texto += "`n`nA regra do Firewall não foi apagada, mas não tem problema: o Arandu já não responde para a rede."
        }
        return $texto
    }

    $rede = Endereco-Rede
    if (-not $rede) {
        return ('Acesso pela rede liberado, mas este computador não está conectado a nenhuma rede agora. ' +
                'Conecte-o ao Wi-Fi ou ao cabo do clube: o endereço para os outros computadores aparece no painel.')
    }
    # Confere pelo IP da rede. Daqui de dentro o Firewall não entra na conta,
    # mas mostra se o Docker passou mesmo a responder fora do 127.0.0.1.
    Etapa 'Conferindo o endereço da rede' 95
    $texto = ("Nos outros computadores conectados à mesma rede (o mesmo Wi-Fi ou cabo), abra o navegador e digite:`n`n" +
              "$rede`n`n" +
              'Este computador precisa ficar ligado para os outros usarem o Arandu. O endereço também aparece no painel.')
    if (-not (Sistema-No-Ar "$rede/api/v3/api-docs")) {
        Log "Sem resposta em $rede."
        $texto += "`n`nNão consegui confirmar a resposta nesse endereço. Se os outros computadores não abrirem, veja o capítulo 9 do manual."
    }
    return $texto
}

function Acao-Diagnostico {
    Etapa 'Gerando relatório de erro' -1
    $arquivo = Join-Path $Raiz "relatorio-arandu-$(Get-Date -Format 'yyyy-MM-dd_HH-mm').txt"
    $docker = Docker-Exe
    $saida = @()
    $saida += "Gerado em: $(Get-Date)"
    $saida += "Windows: $([Environment]::OSVersion.VersionString)"
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $saida += "CPU: $($cpu.Name) | virtualização: $($cpu.VirtualizationFirmwareEnabled) | hipervisor: $((Get-CimInstance Win32_ComputerSystem).HypervisorPresent)"
    $saida += "Docker instalado: $(Docker-Instalado) | reinício pendente: $(Test-Path -LiteralPath $MarcaReinicio)"
    $regra = Get-NetFirewallRule -Name 'AranduDigital-Rede' -ErrorAction SilentlyContinue
    $perfil = (Get-NetConnectionProfile -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Name)=$($_.NetworkCategory)" }) -join ', '
    $saida += "Acesso pela rede: $(Rede-Liberada) | IP: $(Ip-Rede) | regra no Firewall: $([bool]$regra) | redes: $perfil"
    $saida += ''
    foreach ($comando in @(@('version'), @('compose', 'ps', '-a'), @('compose', 'logs', '--no-color', '--tail', '300'))) {
        $saida += "=== docker $($comando -join ' ')"
        Rodar -Exe $docker -Argumentos $comando -Limite 120 -Silencioso | Out-Null
        $saida += $script:UltimaSaida
    }
    $saida += '=== painel.log (fim)'
    if (Test-Path -LiteralPath $ArquivoLog) { $saida += (Get-Content -LiteralPath $ArquivoLog -Tail 300 -Encoding UTF8) -join "`r`n" }

    # Nunca deixa senha ir para o relatório.
    $env = Ler-Env
    $texto = $saida -join "`r`n"
    foreach ($chave in @('MYSQL_ROOT_PASSWORD', 'JWT_SECRET', 'RABBITMQ_PASSWORD', 'EMAIL_SENHA', 'ADMIN_SENHA')) {
        if ($env[$chave]) { $texto = $texto.Replace($env[$chave], '***') }
    }
    [IO.File]::WriteAllText($arquivo, $texto, (New-Object Text.UTF8Encoding($false)))
    Start-Process explorer.exe -ArgumentList "/select,`"$arquivo`""
    return "Relatório salvo em:`n$arquivo`n`nEnvie esse arquivo para a equipe de suporte."
}

# ================================================================ execução com tela de progresso

function Botao-Fim($botao, [string]$texto, [string]$acao) {
    $botao.Text = $texto
    $botao.Tag = $acao
    $botao.Visible = [bool]$texto
    # Enter/Espaço já acionam o botão principal.
    if ($texto -and $botao -eq $BtnFimPrimario) { $botao.Focus() | Out-Null }
}

function Executar([string]$titulo, [scriptblock]$acao) {
    if ($script:Ocupado) { return }
    $script:Ocupado = $true
    $script:UltimaAcao = $acao
    $script:UltimoTitulo = $titulo
    $script:AbrirNoFim = $false
    $script:TituloFim = 'Pronto!'
    $TxtLog.Clear()
    $TxtLog.Visible = $false
    $LblDetalhe.Visible = $true
    $LnkDetalhes.Text = 'Ver detalhes técnicos'
    $LblDetalhe.Text = ''
    $LblDetalhe.ForeColor = $Cores.Carvao
    Botao-Fim $BtnFimPrimario '' ''
    Botao-Fim $BtnFimSecundario '' ''
    $LnkRelatorioErro.Visible = $false
    Mostrar $PgProgresso
    Etapa $titulo -1
    Log "######## $titulo"
    try {
        $r = @(& $acao) | Select-Object -Last 1
        if ($r -eq '__REINICIAR__') { Fim-Reiniciar } else { Fim-Ok ([string]$r) }
    } catch {
        Fim-Erro $_.Exception.Message
    } finally {
        $script:Ocupado = $false
        Atualizar-Status
    }
}

function Fim-Ok([string]$texto) {
    Log "OK: $texto"
    $Barra.Style = 'Continuous'
    $Barra.Value = 100
    $LblEtapa.ForeColor = $Cores.Verde
    $LblEtapa.Text = $script:TituloFim
    $LblDetalhe.Text = $texto
    if ($script:AbrirNoFim) {
        Botao-Fim $BtnFimPrimario 'Abrir o Arandu' 'abrir'
        Botao-Fim $BtnFimSecundario 'Voltar ao painel' 'painel'
    } else {
        Botao-Fim $BtnFimPrimario 'Voltar ao painel' 'painel'
    }
}

function Fim-Erro([string]$texto) {
    Log "ERRO: $texto"
    $Barra.Style = 'Continuous'
    $Barra.Value = 0
    $LblEtapa.ForeColor = $Cores.Vermelho
    $LblEtapa.Text = 'Não deu certo'
    $LblDetalhe.Text = $texto
    Botao-Fim $BtnFimPrimario 'Tentar de novo' 'repetir'
    if (Test-Path -LiteralPath $ArquivoEnv) { Botao-Fim $BtnFimSecundario 'Voltar ao painel' 'painel' }
    else { Botao-Fim $BtnFimSecundario 'Voltar' 'instalar' }
    $LnkRelatorioErro.Visible = $true
}

function Fim-Reiniciar {
    Log 'Reinício pendente.'
    $Barra.Style = 'Continuous'
    $Barra.Value = 100
    $LblEtapa.ForeColor = $Cores.VinhoEscuro
    $LblEtapa.Text = 'Falta só reiniciar o computador'
    $LblDetalhe.Text = ("O Docker Desktop foi instalado. Para ele funcionar, o computador precisa reiniciar.`n`n" +
                        'Depois que o computador ligar e você entrar no Windows, esta janela abre sozinha e termina a instalação. ' +
                        'Salve o que estiver aberto antes de reiniciar.')
    Botao-Fim $BtnFimPrimario 'Reiniciar agora' 'reiniciar'
    Botao-Fim $BtnFimSecundario 'Reiniciar depois' 'fechar'
}

$BtnFimPrimario.Add_Click({ Clique-Fim $this.Tag })
$BtnFimSecundario.Add_Click({ Clique-Fim $this.Tag })
function Clique-Fim([string]$acao) {
    switch ($acao) {
        'abrir'     { Abrir-Navegador; Mostrar-Painel }
        'painel'    { Mostrar-Painel }
        'instalar'  { Mostrar $PgInstalar }
        'repetir'   { Executar $script:UltimoTitulo $script:UltimaAcao }
        'reiniciar' { Start-Process -FilePath 'shutdown.exe' -ArgumentList '/r /t 0' -WindowStyle Hidden; $Form.Close() }
        'fechar'    { $Form.Close() }
    }
}

$LnkDetalhes.Add_LinkClicked({
    $TxtLog.Visible = -not $TxtLog.Visible
    $LblDetalhe.Visible = -not $TxtLog.Visible
    if ($TxtLog.Visible) { $LnkDetalhes.Text = 'Esconder detalhes técnicos' } else { $LnkDetalhes.Text = 'Ver detalhes técnicos' }
})
$LnkRelatorioErro.Add_LinkClicked({ Executar 'Gerando relatório de erro' { Acao-Diagnostico } })
$LnkRelatorio.Add_LinkClicked({ Executar 'Gerando relatório de erro' { Acao-Diagnostico } })
$LnkPasta.Add_LinkClicked({
    New-Item -ItemType Directory -Force -Path $PastaBackups | Out-Null
    Start-Process explorer.exe -ArgumentList "`"$PastaBackups`""
})

# ================================================================ diálogos

# Janela pequena com campos. $Campos: @{ Chave; Rotulo; Tipo = texto|senha|lista; Valor; Opcoes }.
# $Validar recebe o hashtable de valores (lista -> índice) e devolve o texto do
# erro, ou $null. Devolve os valores ou $null se cancelou. Com $Aguarde, a
# janela fica travada mostrando esse texto enquanto $Validar roda (ex.: teste
# do e-mail, que leva alguns segundos).
function Pedir-Campos {
    param([string]$Titulo, [string]$Texto, [object[]]$Campos, [string]$Botao = 'Salvar',
          [scriptblock]$Validar, [string]$LinkTexto, [string]$LinkUrl, [string]$Aguarde)
    $dlg = New-Object Windows.Forms.Form
    $dlg.Text = $Titulo
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.ShowInTaskbar = $false
    $dlg.StartPosition = 'CenterParent'
    $dlg.BackColor = $Cores.Creme
    $dlg.Font = $Fonte
    if ($Form.Icon) { $dlg.Icon = $Form.Icon }

    $y = 18
    $lbl = Novo-Rotulo $Texto 20 $y 440
    $dlg.Controls.Add($lbl)
    $y += $lbl.GetPreferredSize((New-Object Drawing.Size(440, 0))).Height + 10
    if ($LinkTexto) {
        $lnk = Novo-Link $LinkTexto 20 $y
        $lnk.Tag = $LinkUrl
        $lnk.Add_LinkClicked({ Start-Process $this.Tag })
        $dlg.Controls.Add($lnk)
        $y += 28
    }
    $controles = @{}
    foreach ($campo in $Campos) {
        $dlg.Controls.Add((Novo-Rotulo $campo.Rotulo 20 $y 440 0 $FonteForte))
        $y += 22
        if ($campo.Tipo -eq 'lista') {
            $ctl = New-Object Windows.Forms.ComboBox
            $ctl.DropDownStyle = 'DropDownList'
            $ctl.Font = $Fonte
            $ctl.SetBounds(20, $y, 440, 28)
            foreach ($o in $campo.Opcoes) { [void]$ctl.Items.Add($o) }
            if ($ctl.Items.Count -gt 0) { $ctl.SelectedIndex = 0 }
        } else {
            $ctl = Nova-Caixa 20 $y 440 -Senha:($campo.Tipo -eq 'senha')
            if ($campo.Valor) { $ctl.Text = $campo.Valor }
        }
        $dlg.Controls.Add($ctl)
        $controles[$campo.Chave] = $ctl
        $y += 40
    }
    $erro = Novo-Rotulo '' 20 $y 440 58 $Fonte $Cores.Vermelho
    $dlg.Controls.Add($erro)
    $y += 62
    $ok = Novo-Botao $Botao 330 $y 130 38 -Primario
    $cancelar = Novo-Botao 'Cancelar' 190 $y 130 38
    $cancelar.DialogResult = 'Cancel'
    $dlg.Controls.Add($ok)
    $dlg.Controls.Add($cancelar)
    $dlg.AcceptButton = $ok
    $dlg.CancelButton = $cancelar
    $dlg.ClientSize = New-Object Drawing.Size(480, ($y + 56))
    $dlg.Tag = @{ Controles = $controles; Validar = $Validar; Erro = $erro; Resultado = $null; Aguarde = $Aguarde }
    $ok.Add_Click({
        $f = $this.FindForm()
        $t = $f.Tag
        $v = @{}
        foreach ($k in $t.Controles.Keys) {
            $ctl = $t.Controles[$k]
            if ($ctl -is [Windows.Forms.ComboBox]) { $v[$k] = $ctl.SelectedIndex } else { $v[$k] = $ctl.Text }
        }
        $msg = $null
        if ($t.Validar) {
            if ($t.Aguarde) {
                # Janela desabilitada: nem Cancelar nem o X durante o teste.
                $t.Erro.ForeColor = $Cores.Cinza
                $t.Erro.Text = $t.Aguarde
                $f.Enabled = $false
                $f.UseWaitCursor = $true
                Bombear
            }
            try { $msg = & $t.Validar $v }
            finally {
                $f.Enabled = $true
                $f.UseWaitCursor = $false
                $t.Erro.ForeColor = $Cores.Vermelho
                $t.Erro.Text = ''
            }
        }
        if ($msg) { $t.Erro.Text = $msg }
        else { $t.Resultado = $v; $f.DialogResult = 'OK'; $f.Close() }
    })
    $res = $dlg.ShowDialog($Form)
    $valores = $dlg.Tag.Resultado
    $dlg.Dispose()
    if ($res -eq 'OK') { return $valores }
    return $null
}

# ================================================================ painel

function Ultimo-Backup {
    $ultimo = Get-ChildItem -LiteralPath $PastaBackups -Filter 'arandu-*.sql' -ErrorAction SilentlyContinue |
              Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $ultimo) { return 'nenhum ainda' }
    return $ultimo.LastWriteTime.ToString("dd/MM/yyyy 'às' HH:mm")
}

function Atualizar-Status {
    if (-not (Test-Path -LiteralPath $ArquivoEnv)) {
        $LblStatus.ForeColor = $Cores.Cinza
        $LblStatus.Text = 'Ainda não instalado neste computador'
        return
    }
    $noAr = Sistema-No-Ar
    if ($noAr) {
        $LblStatus.ForeColor = $Cores.Verde
        $LblStatus.Text = "● Ligado — $(Endereco)"
        $BtnLigar.Text = 'Desligar'
    } else {
        $LblStatus.ForeColor = $Cores.Vermelho
        $LblStatus.Text = '● Desligado'
        $BtnLigar.Text = 'Ligar'
    }
    $valores = Ler-Env
    $linhas = @("Último backup: $(Ultimo-Backup). Um backup automático é feito todo dia com o sistema ligado.")
    if ($valores['EMAIL_SENHA']) { $linhas += "Envio de e-mails: ligado, pela conta $($valores['EMAIL_USUARIO'])." }
    else { $linhas += 'Envio de e-mails: desligado. Para ligar, clique em "E-mail do sistema".' }
    if ($valores['ARANDU_ENDERECO'] -eq '0.0.0.0') {
        $BtnRede.Text = 'Fechar o acesso pela rede'
        $rede = Endereco-Rede
        if ($rede) { $linhas += "Outros computadores da rede: liberado, pelo endereço $rede" }
        else { $linhas += 'Outros computadores da rede: liberado, mas este computador está sem rede agora.' }
    } else {
        $BtnRede.Text = 'Usar em outros computadores'
        $linhas += 'Outros computadores da rede: sem acesso (só este computador abre o Arandu).'
    }
    $linhas += "Pasta da instalação: $Raiz"
    $LblInfo.Text = $linhas -join "`n"
}

function Mostrar-Painel {
    Mostrar $PgPainel
    $BtnAbrir.Focus() | Out-Null
    Atualizar-Status
}

$BtnAbrir.Add_Click({
    if (Sistema-No-Ar) { Abrir-Navegador; return }
    Executar 'Ligando o Arandu' { $r = Acao-Ligar; if ($r -ne '__REINICIAR__') { Abrir-Navegador }; $r }
})

$BtnLigar.Add_Click({
    if ($BtnLigar.Text -eq 'Desligar') {
        if (-not (Perguntar 'Desligar o Arandu? Ninguém vai conseguir usar o sistema até ele ser ligado de novo.')) { return }
        Executar 'Desligando o Arandu' { Acao-Desligar }
    } else {
        Executar 'Ligando o Arandu' { Acao-Ligar }
    }
})

$BtnBackup.Add_Click({ Executar 'Fazendo backup' { Acao-Backup } })

$BtnRestaurar.Add_Click({
    $arquivos = @(Get-ChildItem -LiteralPath $PastaBackups -Filter 'arandu-*.sql' -ErrorAction SilentlyContinue |
                  Sort-Object LastWriteTime -Descending)
    if ($arquivos.Count -eq 0) { Mensagem "Nenhum backup encontrado na pasta:`n$PastaBackups"; return }
    $opcoes = foreach ($a in $arquivos) {
        if ($a.Length -ge 1MB) { $tam = '{0:N1} MB' -f ($a.Length / 1MB) } else { $tam = '{0:N0} KB' -f [Math]::Ceiling($a.Length / 1KB) }
        $tipo = 'manual'
        if ($a.Name -like 'arandu-auto-*') { $tipo = 'automático' }
        elseif ($a.Name -like '*antes-de-restaurar*') { $tipo = 'antes de restaurar' }
        elseif ($a.Name -like '*antes-de-atualizar*') { $tipo = 'antes de atualizar' }
        '{0}  —  {1}  ({2})' -f $a.LastWriteTime.ToString('dd/MM/yyyy HH:mm'), $tipo, $tam
    }
    $v = Pedir-Campos -Titulo 'Restaurar backup' -Botao 'Restaurar' `
        -Texto 'Escolha o backup. Todos os dados atuais serão substituídos pelos dele (antes disso, uma cópia dos dados atuais é guardada).' `
        -Campos @(@{ Chave = 'i'; Rotulo = 'Backup'; Tipo = 'lista'; Opcoes = @($opcoes) })
    if (-not $v) { return }
    $alvo = $arquivos[[int]$v.i]
    # Backup sem nenhum usuário trancaria todo mundo fora.
    if (-not (Select-String -LiteralPath $alvo.FullName -Pattern 'INSERT INTO `Usuario`' -SimpleMatch -Quiet)) {
        Mensagem "Esse backup não tem nenhum usuário cadastrado: restaurá-lo deixaria ninguém conseguir entrar. Escolha outro. Nada foi alterado." 'Warning'
        return
    }
    if (-not (Perguntar "Substituir TODOS os dados atuais pelos do backup de $($alvo.LastWriteTime.ToString('dd/MM/yyyy HH:mm'))?" 'Warning')) { return }
    $script:AlvoRestaurar = $alvo
    Executar 'Restaurando backup' { Acao-Restaurar $script:AlvoRestaurar }
})

$BtnSenha.Add_Click({
    if (-not (Sistema-No-Ar)) { Mensagem 'Ligue o Arandu primeiro (botão Ligar) e depois tente de novo.'; return }
    $sql = 'SELECT u.email, c.Nome, u.ativo FROM Usuario u JOIN Cargo c ON c.idCargo = u.fkCargo ORDER BY u.fkCargo, u.email'
    $codigo = Rodar -Exe (Docker-Exe) -Silencioso -Limite 60 -Argumentos @('compose', 'exec', '-T', 'mysql', 'sh', '-c',
        "MYSQL_PWD=`$MYSQL_ROOT_PASSWORD mysql -uroot -N -B clube_tamoios -e '$sql'")
    if ($codigo -ne 0) { Mensagem 'Não consegui ler os usuários. Tente de novo em alguns segundos.' 'Warning'; return }
    $usuarios = @($script:UltimaSaida -split "`r?`n" | Where-Object { $_ -match "`t" } | ForEach-Object {
        $campos = $_ -split "`t"
        [pscustomobject]@{ Email = $campos[0]; Cargo = $campos[1]; Ativo = ($campos[2] -eq '1') }
    })

    $valores = Ler-Env
    if ($usuarios.Count -eq 0) {
        $v = Pedir-Campos -Titulo 'Criar acesso do Diretor' -Botao 'Criar' `
            -Texto 'O sistema está sem nenhum usuário. Crie um novo acesso de Diretor.' `
            -Campos @(@{ Chave = 'nome'; Rotulo = 'Nome'; Tipo = 'texto' },
                      @{ Chave = 'email'; Rotulo = 'E-mail (login)'; Tipo = 'texto' },
                      @{ Chave = 's1'; Rotulo = 'Senha (mínimo 8 caracteres)'; Tipo = 'senha' },
                      @{ Chave = 's2'; Rotulo = 'Repita a senha'; Tipo = 'senha' }) `
            -Validar {
                param($v)
                $v.email = $v.email.Trim().ToLower()
                if (-not (Email-Valido $v.email)) { return 'Isso não parece um e-mail válido.' }
                return (Validar-Senha $v.s1 $v.s2)
            }
        if (-not $v) { return }
        $nome = $v.nome.Trim().Replace("'", '')
        if (-not $nome) { $nome = 'Administrador' }
        $valores['ADMIN_NOME'] = $nome
        $valores['ADMIN_EMAIL'] = $v.email
        $valores['ADMIN_SENHA'] = $v.s1
        $valores['ADMIN_REDEFINIR'] = ''
        Gravar-Env $valores
        Executar 'Criando o acesso' { Acao-AplicarEnv 'Acesso criado. Já dá para entrar no sistema com ele.' }
        return
    }

    $opcoes = foreach ($u in $usuarios) {
        $s = "$($u.Email)  ($($u.Cargo))"
        if (-not $u.Ativo) { $s += ' — desativado, será reativado' }
        $s
    }
    $v = Pedir-Campos -Titulo 'Redefinir senha' -Botao 'Trocar senha' `
        -Texto 'Escolha o usuário e digite a senha nova. Use isto quando alguém esqueceu a senha.' `
        -Campos @(@{ Chave = 'i'; Rotulo = 'Usuário'; Tipo = 'lista'; Opcoes = @($opcoes) },
                  @{ Chave = 's1'; Rotulo = 'Senha nova (mínimo 8 caracteres)'; Tipo = 'senha' },
                  @{ Chave = 's2'; Rotulo = 'Repita a senha nova'; Tipo = 'senha' }) `
        -Validar { param($v) return (Validar-Senha $v.s1 $v.s2) }
    if (-not $v) { return }
    $alvo = $usuarios[[int]$v.i]
    $valores['ADMIN_EMAIL'] = $alvo.Email
    $valores['ADMIN_SENHA'] = $v.s1
    $valores['ADMIN_REDEFINIR'] = 'true'
    Gravar-Env $valores
    $script:MsgSenha = "Senha de $($alvo.Email) trocada. Já dá para entrar com a senha nova."
    Executar 'Trocando a senha' { Acao-AplicarEnv $script:MsgSenha }
})

$BtnAtualizar.Add_Click({
    if (-not (Perguntar 'Baixar e instalar a versão mais recente do Arandu? Um backup é feito antes, e o sistema fica fora do ar por alguns minutos.')) { return }
    Executar 'Atualizando o Arandu' { Acao-Atualizar }
})

$BtnEmail.Add_Click({
    $valores = Ler-Env
    # Sem senha, o EMAIL_USUARIO pode ser o padrão antigo da equipe: não sugere.
    $contaAtual = ''
    if ($valores['EMAIL_SENHA']) { $contaAtual = $valores['EMAIL_USUARIO'] }
    $v = Pedir-Campos -Titulo 'E-mail do sistema' -Botao 'Salvar' `
        -Texto ('O Arandu manda e-mails com os eventos da agenda e os avisos de documentos. ' + $TextoSenhaApp) `
        -LinkTexto 'Criar a senha de app no Google' -LinkUrl $UrlSenhaApp `
        -Aguarde 'Mandando um e-mail de teste para a conta...' `
        -Campos @(@{ Chave = 'usuario'; Rotulo = 'Conta Gmail do clube'; Tipo = 'texto'; Valor = $contaAtual },
                  @{ Chave = 'senha'; Rotulo = 'Senha de app (16 letras)'; Tipo = 'senha' }) `
        -Validar {
            param($v)
            $v.usuario = $v.usuario.Trim().ToLower()
            $v.senha = $v.senha -replace '\s', ''
            $erro = Validar-ContaEmail $v.usuario $v.senha
            if ($erro) { return $erro }
            return (Testar-Email $v.usuario $v.senha)
        }
    if (-not $v) { return }
    $valores['EMAIL_SERVIDOR'] = 'smtp.gmail.com'
    $valores['EMAIL_PORTA'] = '587'
    $valores['EMAIL_USUARIO'] = $v.usuario
    $valores['EMAIL_SENHA'] = $v.senha
    Gravar-Env $valores
    $script:MsgEmail = ("Envio de e-mails ligado. Os avisos do Arandu passam a sair pela conta $($v.usuario).`n`n" +
                        'Um e-mail de teste foi enviado para essa conta: confira na caixa de entrada.')
    Executar 'Ligando o envio de e-mails' { Acao-AplicarEnv $script:MsgEmail }
})

$BtnRede.Add_Click({
    if (Rede-Liberada) {
        if (-not (Perguntar ("Fechar o acesso pela rede? Os outros computadores deixam de abrir o Arandu, mas neste computador ele continua funcionando.`n`n" +
                             'O Windows vai pedir permissão de administrador para fechar a porta no Firewall.'))) { return }
        Executar 'Fechando o acesso pela rede' { Acao-Rede $false }
        return
    }
    $porta = (Ler-Env)['ARANDU_PORTA']
    $liberar = Perguntar ("Deixar os outros computadores conectados à mesma rede deste (o mesmo Wi-Fi ou cabo) usarem o Arandu?`n`n" +
        "O Windows vai pedir permissão de administrador para abrir a porta $porta no Firewall. Só entram computadores da rede local. Pela internet, ninguém entra.`n`n" +
        'Libere só na rede do clube ou na de casa. Numa rede pública (Wi-Fi aberto, de shopping ou de escola), ' +
        "qualquer pessoa conectada a ela também chegaria à tela de login do Arandu.`n`n" +
        'Este computador precisa ficar ligado para os outros usarem.')
    if (-not $liberar) { return }
    Executar 'Liberando o acesso pela rede' { Acao-Rede $true }
})

# ================================================================ instalação

# 1º passo: acesso do Diretor. Só valida e passa para a página do e-mail.
$BtnInstalar.Add_Click({
    $nome = $TxtNome.Text.Trim().Replace("'", '')
    $email = $TxtEmail.Text.Trim().ToLower()
    $erro = $null
    if (-not $nome) { $erro = 'Digite o seu nome.' }
    elseif (-not (Email-Valido $email)) { $erro = 'Isso não parece um e-mail válido.' }
    else { $erro = Validar-Senha $TxtSenha.Text $TxtSenha2.Text }
    if ($erro) { $LblErroInstalar.Text = $erro; return }
    $LblErroInstalar.Text = ''

    $script:PortaInstalar = $null
    foreach ($candidata in @(80, 8080, 8888, 9080)) {
        if (Porta-Livre $candidata) { $script:PortaInstalar = $candidata; break }
    }
    if (-not $script:PortaInstalar) { $LblErroInstalar.Text = 'Não achei uma porta livre (80, 8080, 8888, 9080). Feche outros programas de servidor e tente de novo.'; return }

    # O e-mail do Diretor costuma ser o próprio Gmail do clube.
    if (-not $TxtGmail.Text.Trim() -and $email -like '*@gmail.com') { $TxtGmail.Text = $email }
    $LblErroEmail.Text = ''
    Mostrar $PgEmail
    $TxtGmail.Focus() | Out-Null
})

$BtnVoltarEmail.Add_Click({ Mostrar $PgInstalar; $TxtNome.Focus() | Out-Null })
$LnkSenhaApp.Add_LinkClicked({ Start-Process $UrlSenhaApp })
$ChkMostrarSenhaApp.Add_CheckedChanged({ $TxtSenhaApp.UseSystemPasswordChar = -not $ChkMostrarSenhaApp.Checked })

# 2º passo: testa a conta de e-mail e instala.
$BtnInstalarEmail.Add_Click({
    if ($script:Ocupado) { return }
    $usuario = $TxtGmail.Text.Trim().ToLower()
    $senha = $TxtSenhaApp.Text -replace '\s', ''
    $erro = Validar-ContaEmail $usuario $senha
    if (-not $erro) {
        $LblErroEmail.Text = ''
        $textoAntes = $LblTesteEmail.Text
        $LblTesteEmail.Text = 'Mandando um e-mail de teste para a conta...'
        # Ocupado: fechar a janela no meio do teste pede confirmação.
        $script:Ocupado = $true
        $PgEmail.Enabled = $false
        $Form.UseWaitCursor = $true
        try { $erro = Testar-Email $usuario $senha }
        finally {
            $script:Ocupado = $false
            $PgEmail.Enabled = $true
            $Form.UseWaitCursor = $false
            $LblTesteEmail.Text = $textoAntes
        }
    }
    if ($erro) { $LblErroEmail.Text = $erro; return }
    Iniciar-Instalacao $usuario $senha
})

$LnkSemEmail.Add_LinkClicked({ if (-not $script:Ocupado) { Iniciar-Instalacao '' '' } })

function Iniciar-Instalacao([string]$usuario, [string]$senha) {
    Gravar-Env @{
        ADMIN_NOME          = $TxtNome.Text.Trim().Replace("'", '')
        ADMIN_EMAIL         = $TxtEmail.Text.Trim().ToLower()
        ADMIN_SENHA         = $TxtSenha.Text
        ARANDU_PORTA        = $script:PortaInstalar
        MYSQL_ROOT_PASSWORD = Novo-Segredo 24
        JWT_SECRET          = Novo-Segredo 48
        RABBITMQ_PASSWORD   = Novo-Segredo 24
        EMAIL_SERVIDOR      = 'smtp.gmail.com'
        EMAIL_PORTA         = '587'
        EMAIL_USUARIO       = $usuario
        EMAIL_SENHA         = $senha
    }
    $TxtSenha.Text = ''
    $TxtSenha2.Text = ''
    $TxtSenhaApp.Text = ''
    $LblStatus.Text = 'Instalando...'
    Executar 'Instalando o Arandu' { Acao-Ligar }
}

# ================================================================ início

function Iniciar-Tela {
    if (Reinicio-Pendente) {
        Mostrar $PgProgresso
        Fim-Reiniciar
        $LblDetalhe.Text = "O computador ainda não reiniciou depois da instalação do Docker.`n`n" + $LblDetalhe.Text
        Atualizar-Status
        return
    }
    if (-not (Test-Path -LiteralPath $ArquivoEnv)) {
        if (-not (Docker-Instalado)) {
            $LblAvisoDocker.Text = ('Este computador ainda não tem o Docker Desktop, o programa que roda o Arandu. ' +
                'Ele vai ser baixado e instalado sozinho (cerca de 600 MB), e o computador vai precisar reiniciar uma vez no meio do caminho.')
        }
        Atualizar-Status
        Mostrar $PgInstalar
        $TxtNome.Focus() | Out-Null
        return
    }
    # Senha do Diretor ainda no .env = instalação não terminou (ex.: voltou do
    # reinício depois de instalar o Docker). Continua de onde parou.
    if ((Ler-Env)['ADMIN_SENHA'] -and -not (Sistema-No-Ar)) {
        Executar 'Terminando a instalação' { Acao-Ligar }
        return
    }
    Mostrar-Painel
}

$Form.Add_Shown({
    $Form.Activate()
    try { Iniciar-Tela } catch { Mensagem "Erro inesperado: $($_.Exception.Message)" 'Error'; Mostrar-Painel }
})

$Form.Add_FormClosing({
    param($s, $e)
    if ($script:Ocupado) {
        $sair = Perguntar 'Uma operação ainda está em andamento. Fechar mesmo assim? (o que já começou continua no Docker)' 'Warning'
        if (-not $sair) { $e.Cancel = $true; return }
        $script:Encerrar = $true
    }
})

$Relogio = New-Object Windows.Forms.Timer
$Relogio.Interval = 15000
$Relogio.Add_Tick({ if (-not $script:Ocupado -and $PgPainel.Visible) { Atualizar-Status } })
$Relogio.Start()

[Windows.Forms.Application]::Run($Form)
$script:Trava.ReleaseMutex()
