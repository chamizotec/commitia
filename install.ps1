<#
.SYNOPSIS
Instala o CommitIA no Windows sem instalador .exe (PowerShell puro, per-user, sem admin).

.DESCRIPTION
Este script e texto simples e auditavel. Ele NAO baixa nem executa nenhum .exe.
O que ele faz:
  1. Obtem bin/commitia (script bash) e o atalho commitia.cmd de uma origem
     (pasta local, ZIP portatil, URL base/mirror interno ou GitHub).
  2. Confere o SHA256 quando existe um arquivo SHA256SUMS ao lado da origem.
  3. Copia os arquivos para %LOCALAPPDATA%\commitia (ou -InstallDir),
     normalizando os finais de linha (LF no bin/commitia, CRLF no .cmd).
  4. Adiciona a pasta ao PATH do USUARIO (HKCU) e grava COMMITIA_GIT_BASH
     quando encontra o Git Bash. Nao altera nada em HKLM nem exige administrador.
  5. Avisa se o Git para Windows nao existe (sugere winget; so instala com -InstallGit).

E idempotente: rodar de novo atualiza/reinstala. Funciona no Windows PowerShell 5.1 e no PowerShell 7+.

.PARAMETER InstallDir
Pasta de instalacao. Padrao: %LOCALAPPDATA%\commitia

.PARAMETER Source
Origem dos arquivos. Aceita:
  - pasta local (repositorio clonado ou ZIP portatil extraido);
  - arquivo .zip portatil (local ou URL https);
  - URL base com o mesmo layout do repositorio (<base>/bin/commitia e
    <base>/installer/commitia.cmd), por exemplo um mirror interno.
Se existir <origem>/SHA256SUMS (ou, para .zip, SHA256SUMS na mesma pasta/URL), ele e usado.

.PARAMETER Version
Instala uma versao publicada (ex.: 1.0.20): baixa o ZIP portatil da release do GitHub
e confere o SHA256SUMS da release.

.PARAMETER Ref
Branch, tag ou commit do GitHub para baixar os arquivos (padrao: main).

.PARAMETER Uninstall
Remove o CommitIA instalado (arquivos, entrada no PATH e COMMITIA_GIT_BASH criada por este script).
Nao apaga ~/.commitiarc nem ~/.commitia.

.PARAMETER NoPath
Nao altera PATH nem variaveis de ambiente do usuario (so copia os arquivos).

.PARAMETER InstallGit
Se o Git para Windows nao for encontrado, tenta instala-lo com o winget.

.PARAMETER RequireChecksum
Falha se nao for possivel verificar o SHA256 (sem SHA256SUMS ou sem entrada correspondente).

.PARAMETER DryRun
Mostra o que seria feito sem alterar nada (equivale a -WhatIf).

.PARAMETER EnvRegistryKey
Chave de registro usada como "ambiente do usuario". Apenas para testes; padrao HKCU:\Environment.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\install.ps1

.EXAMPLE
irm https://raw.githubusercontent.com/chamizotec/commitia/main/install.ps1 | iex

.EXAMPLE
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/chamizotec/commitia/main/install.ps1))) -Version 1.0.20

.EXAMPLE
.\install.ps1 -Source D:\mirror\commitia-1.0.20-portable.zip -RequireChecksum

.EXAMPLE
.\install.ps1 -Uninstall
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'commitia'),
    [string]$Source,
    [string]$Version,
    [string]$Ref,
    [switch]$Uninstall,
    [switch]$NoPath,
    [switch]$InstallGit,
    [switch]$RequireChecksum,
    [switch]$DryRun,
    [string]$EnvRegistryKey = 'HKCU:\Environment'
)

function Invoke-CommitiaInstall {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    $dry = [bool]($WhatIfPreference -or $DryRun)
    $repoSlug = 'chamizotec/commitia'
    $realEnv = ($EnvRegistryKey -eq 'HKCU:\Environment')
    $touchEnv = (-not $NoPath)
    $InstallDir = [IO.Path]::GetFullPath($InstallDir)

    # TLS 1.2 (o Windows PowerShell 5.1 pode usar um padrao antigo) e proxy corporativo
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
    try { [Net.WebRequest]::DefaultWebProxy.Credentials = [Net.CredentialCache]::DefaultNetworkCredentials } catch { }

    # ---------------------------------------------------------------- saida
    function Say([string]$Text, [string]$Color = 'Gray') { Write-Host $Text -ForegroundColor $Color }
    function Step([string]$Text) { Say ('==> ' + $Text) 'Cyan' }
    function Ok([string]$Text) { Say ('  [ok] ' + $Text) 'Green' }
    function Warn2([string]$Text) { Say ('  [aviso] ' + $Text) 'Yellow' }
    function Plan([string]$Text) { Say ('  [dry-run] ' + $Text) 'DarkYellow' }

    # ---------------------------------------------------------------- bytes e texto
    $latin1 = [Text.Encoding]::GetEncoding(28591)   # 1 byte <-> 1 char: conversao sem perdas

    function ConvertTo-Eol([byte[]]$Bytes, [string]$Eol) {
        $text = $latin1.GetString($Bytes)
        $bom = [string][char]0xEF + [char]0xBB + [char]0xBF
        if ($text.StartsWith($bom, [StringComparison]::Ordinal)) {
            $text = $text.Substring(3)   # remove BOM UTF-8 (quebraria o shebang)
        }
        $text = $text.Replace("`r`n", "`n")
        if ($Eol -eq 'CRLF') { $text = $text.Replace("`n", "`r`n") }
        return , $latin1.GetBytes($text)
    }

    function Get-Sha256Hex([byte[]]$Bytes) {
        $sha = [Security.Cryptography.SHA256]::Create()
        try { return (($sha.ComputeHash($Bytes) | ForEach-Object { $_.ToString('x2') }) -join '') }
        finally { $sha.Dispose() }
    }

    function Get-ScriptVersion([string]$Path) {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
        $m = Select-String -LiteralPath $Path -Pattern '^VERSION="([^"]+)"' -List
        if ($m) { return $m.Matches[0].Groups[1].Value }
        return $null
    }

    # ---------------------------------------------------------------- SHA256SUMS
    function ConvertFrom-Sums([string]$Text) {
        $map = @{}
        if ($Text) {
            foreach ($line in ($Text -split "`n")) {
                if ($line -match '^\s*([0-9a-fA-F]{64})\s+\*?(.+?)\s*$') {
                    $name = ($Matches[2] -replace '\\', '/') -replace '^\./', ''
                    $map[$name] = $Matches[1].ToLower()
                }
            }
        }
        return $map
    }

    # Retorna $true se conferiu, $false se nao ha entrada; lanca erro se o hash difere.
    function Confirm-Hash($Sums, [string[]]$Names, [byte[]]$Raw, [byte[]]$Alt) {
        if (-not $Sums -or $Sums.Count -eq 0) { return $false }
        foreach ($n in $Names) {
            $leaf = ($n -split '/')[-1]
            foreach ($k in @($Sums.Keys)) {
                if ($k -eq $n -or ($k -split '/')[-1] -eq $leaf) {
                    $expected = $Sums[$k]
                    $got = Get-Sha256Hex $Raw
                    if ($got -ne $expected -and $Alt) { $got = Get-Sha256Hex $Alt }
                    if ($got -ne $expected) {
                        throw "SHA256 incorreto para '$k' (esperado $expected, obtido $got). Instalacao cancelada."
                    }
                    Ok "SHA256 conferido: $k"
                    return $true
                }
            }
        }
        return $false
    }

    # ---------------------------------------------------------------- rede e arquivos
    function Get-RemoteBytes([string]$Url, [bool]$Optional = $false) {
        $tmp = [IO.Path]::GetTempFileName()
        try {
            Invoke-WebRequest -Uri $Url -UseBasicParsing -OutFile $tmp -ErrorAction Stop | Out-Null
            return , [IO.File]::ReadAllBytes($tmp)
        } catch {
            if ($Optional) { return $null }
            throw "Falha ao baixar $Url : $($_.Exception.Message)"
        } finally {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
    }

    function Read-OptionalFile([string]$Path) {
        if (Test-Path -LiteralPath $Path -PathType Leaf) { return , [IO.File]::ReadAllBytes($Path) }
        return $null
    }

    function Write-FileAtomic([string]$Dest, [byte[]]$Bytes) {
        $tmp = $Dest + '.new'
        try {
            [IO.File]::WriteAllBytes($tmp, $Bytes)
            Move-Item -LiteralPath $tmp -Destination $Dest -Force
        } catch {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
            throw "Nao foi possivel gravar '$Dest' (feche terminais/processos que estejam usando o commitia): $($_.Exception.Message)"
        }
    }

    function Expand-ZipSafe([string]$ZipPath, [string]$Dest) {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        New-Item -ItemType Directory -Force -Path $Dest | Out-Null
        $root = [IO.Path]::GetFullPath($Dest).TrimEnd('\') + '\'
        $zip = [IO.Compression.ZipFile]::OpenRead($ZipPath)
        try {
            foreach ($entry in $zip.Entries) {
                if (-not $entry.Name) { continue }   # entrada de pasta
                $target = [IO.Path]::GetFullPath((Join-Path $Dest ($entry.FullName -replace '/', '\')))
                if (-not $target.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
                    throw "ZIP invalido: entrada fora da pasta de destino ($($entry.FullName))"
                }
                New-Item -ItemType Directory -Force -Path (Split-Path $target -Parent) | Out-Null
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $true)
            }
        } finally { $zip.Dispose() }
    }

    # ---------------------------------------------------------------- Git Bash
    function Find-GitBash {
        $c = New-Object System.Collections.Generic.List[string]
        if ($env:COMMITIA_GIT_BASH) { $c.Add($env:COMMITIA_GIT_BASH) }
        foreach ($hive in 'HKLM:', 'HKCU:') {
            foreach ($sub in 'SOFTWARE\GitForWindows', 'SOFTWARE\WOW6432Node\GitForWindows') {
                try {
                    $ip = (Get-ItemProperty -LiteralPath "$hive\$sub" -Name InstallPath -ErrorAction Stop).InstallPath
                    if ($ip) { $c.Add((Join-Path $ip 'bin\bash.exe')) }
                } catch { }
            }
        }
        foreach ($root in @($env:ProgramFiles, ${env:ProgramFiles(x86)}, (Join-Path $env:LOCALAPPDATA 'Programs'))) {
            if ($root) { $c.Add((Join-Path $root 'Git\bin\bash.exe')) }
        }
        $g = Get-Command git.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($g) { $c.Add((Join-Path (Split-Path (Split-Path $g.Source -Parent) -Parent) 'bin\bash.exe')) }
        foreach ($p in $c) {
            # Nunca usar o bash.exe do System32: e o WSL, nao o Git Bash
            if ($p -and ($p -notmatch '\\Windows\\System32\\') -and (Test-Path -LiteralPath $p -PathType Leaf)) { return $p }
        }
        return $null
    }

    # ---------------------------------------------------------------- PATH / ambiente do usuario
    function Get-UserEnvRaw([string]$Name) {
        $k = Get-Item -LiteralPath $EnvRegistryKey -ErrorAction SilentlyContinue
        if (-not $k) { return $null }
        return $k.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
    }

    function Set-UserEnvRaw([string]$Name, [string]$Value, [string]$Kind) {
        if (-not (Test-Path -LiteralPath $EnvRegistryKey)) { New-Item -Path $EnvRegistryKey -Force | Out-Null }
        Set-ItemProperty -LiteralPath $EnvRegistryKey -Name $Name -Value $Value -Type $Kind
    }

    function Remove-UserEnv([string]$Name) {
        if ($null -ne (Get-UserEnvRaw $Name)) { Remove-ItemProperty -LiteralPath $EnvRegistryKey -Name $Name -ErrorAction SilentlyContinue }
    }

    function Format-PathEntry([string]$Entry) {
        return [Environment]::ExpandEnvironmentVariables($Entry).Trim().TrimEnd('\')
    }

    function Send-EnvChange {
        # Avisa o Explorer/novos terminais que o ambiente mudou (WM_SETTINGCHANGE), sem P/Invoke
        if (-not $realEnv) { return }
        try {
            [Environment]::SetEnvironmentVariable('COMMITIA_ENV_REFRESH', '1', 'User')
            [Environment]::SetEnvironmentVariable('COMMITIA_ENV_REFRESH', $null, 'User')
        } catch { }
    }

    function Add-ToUserPath([string]$Dir) {
        $raw = [string](Get-UserEnvRaw 'Path')
        $entries = @($raw -split ';' | Where-Object { $_ -ne '' })
        $want = Format-PathEntry $Dir
        foreach ($e in $entries) { if ((Format-PathEntry $e) -ieq $want) { return $false } }
        Set-UserEnvRaw 'Path' ((@($entries) + $Dir) -join ';') 'ExpandString'
        return $true
    }

    function Remove-FromUserPath([string]$Dir) {
        $raw = [string](Get-UserEnvRaw 'Path')
        if (-not $raw) { return $false }
        $want = Format-PathEntry $Dir
        $entries = @($raw -split ';' | Where-Object { $_ -ne '' })
        $kept = @($entries | Where-Object { (Format-PathEntry $_) -ine $want })
        if ($kept.Count -eq $entries.Count) { return $false }
        Set-UserEnvRaw 'Path' ($kept -join ';') 'ExpandString'
        return $true
    }

    # ---------------------------------------------------------------- arquivos gerenciados
    $managed = @('commitia', 'commitia.cmd', 'LICENSE', 'install.ps1', '.commitia-install.json')
    $markerPath = Join-Path $InstallDir '.commitia-install.json'

    function Read-Marker {
        if (Test-Path -LiteralPath $markerPath) {
            try { return (Get-Content -LiteralPath $markerPath -Raw | ConvertFrom-Json) } catch { }
        }
        return $null
    }

    # ================================================================ DESINSTALAR
    if ($Uninstall) {
        Step "Desinstalando o CommitIA de $InstallDir"
        $marker = Read-Marker
        $hadFiles = Test-Path -LiteralPath $InstallDir
        if (Get-ChildItem -LiteralPath $InstallDir -Filter 'unins*.exe' -ErrorAction SilentlyContinue) {
            Warn2 'Esta pasta tambem tem um desinstalador do instalador .exe (unins000.exe); a entrada em Aplicativos instalados pode continuar listada.'
        }
        if ($dry) {
            if ($hadFiles) { Plan "removeria: $($managed -join ', ') em $InstallDir (e a pasta, se ficar vazia)" } else { Plan 'nada instalado nessa pasta' }
            if ($touchEnv) { Plan "removeria $InstallDir do PATH do usuario ($EnvRegistryKey)" }
            if ($touchEnv -and $marker -and $marker.gitBashSet) { Plan 'removeria COMMITIA_GIT_BASH do ambiente do usuario' }
            return
        }
        if ($hadFiles) {
            foreach ($f in ($managed + @('commitia.new', 'commitia.cmd.new'))) {
                $p = Join-Path $InstallDir $f
                if (Test-Path -LiteralPath $p) {
                    try { Remove-Item -LiteralPath $p -Force } catch { throw "Nao foi possivel remover '$p' (feche terminais que usem o commitia): $($_.Exception.Message)" }
                }
            }
            if (-not (Get-ChildItem -LiteralPath $InstallDir -Force -ErrorAction SilentlyContinue)) {
                Remove-Item -LiteralPath $InstallDir -Force -ErrorAction SilentlyContinue
            }
            Ok 'Arquivos removidos'
        } else {
            Warn2 "Nada instalado em $InstallDir"
        }
        if ($touchEnv) {
            if (Remove-FromUserPath $InstallDir) { Ok 'Removido do PATH do usuario' }
            if ($marker -and $marker.gitBashSet) {
                Remove-UserEnv 'COMMITIA_GIT_BASH'
                Ok 'COMMITIA_GIT_BASH removido'
            }
            Send-EnvChange
        }
        Say 'Mantidos: ~/.commitiarc e ~/.commitia (suas configuracoes). Abra um novo terminal para atualizar o PATH.'
        return
    }

    # ================================================================ INSTALAR
    # --- 1. escolher a origem
    $zipName = $null
    $kind = $null     # dir | url | zip | zipurl
    $loc = $null
    $label = $null
    if ($Source) {
        $loc = $Source
        if ($Source -match '^https?://') {
            if ($Source -match '\.zip(\?.*)?$') { $kind = 'zipurl' } else { $kind = 'url'; $loc = $Source.TrimEnd('/') }
        } else {
            if (-not (Test-Path -LiteralPath $Source)) { throw "Origem nao encontrada: $Source" }
            $loc = (Resolve-Path -LiteralPath $Source).ProviderPath
            if (Test-Path -LiteralPath $loc -PathType Container) { $kind = 'dir' } elseif ($loc -match '\.zip$') { $kind = 'zip' } else { throw "-Source deve ser uma pasta, um .zip ou uma URL: $Source" }
        }
        $label = "origem informada ($loc)"
    } elseif ($Version) {
        $v = $Version.TrimStart('v', 'V')
        if ($v -notmatch '^\d+\.\d+\.\d+([.\-+][0-9A-Za-z.\-+]*)?$') { throw "Versao invalida: '$Version' (use o formato 1.2.3)" }
        $kind = 'zipurl'
        $loc = "https://github.com/$repoSlug/releases/download/v$v/commitia-$v-portable.zip"
        $label = "release v$v do GitHub"
    } elseif ($Ref) {
        $kind = 'url'
        $loc = "https://raw.githubusercontent.com/$repoSlug/$Ref"
        $label = "GitHub (ref $Ref)"
    } elseif ($PSScriptRoot -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'bin\commitia'))) {
        $kind = 'dir'
        $loc = $PSScriptRoot
        $label = "pasta deste script ($loc)"
    } elseif ($env:COMMITIA_REPO_RAW_URL) {
        $kind = 'url'
        $loc = $env:COMMITIA_REPO_RAW_URL.TrimEnd('/')
        $label = "COMMITIA_REPO_RAW_URL ($loc)"
    } else {
        $kind = 'url'
        $loc = "https://raw.githubusercontent.com/$repoSlug/main"
        $label = 'GitHub (main)'
    }

    $mirrorBase = $null
    if ($kind -eq 'url' -and $Source) { $mirrorBase = $loc }

    Step "Instalando o CommitIA em $InstallDir"
    Say "  Origem: $label"

    $prevVersion = Get-ScriptVersion (Join-Path $InstallDir 'commitia')

    # --- 2. Git Bash
    $gitBash = Find-GitBash
    if ($gitBash) {
        Ok "Git Bash: $gitBash"
    } else {
        Warn2 'Git para Windows (Git Bash) nao encontrado. O commitia precisa dele para executar.'
        Say '        Instale com: winget install --id Git.Git -e --source winget' 'Yellow'
        Say '        ou baixe em https://git-scm.com/download/win (ou use o Git ja aprovado na sua empresa).' 'Yellow'
        if ($InstallGit) {
            if ($dry) {
                Plan 'executaria: winget install --id Git.Git -e --source winget --silent'
            } elseif (Get-Command winget.exe -ErrorAction SilentlyContinue) {
                Step 'Instalando o Git com o winget (-InstallGit)'
                & winget.exe install --id Git.Git -e --source winget --silent --accept-package-agreements --accept-source-agreements
                $gitBash = Find-GitBash
                if ($gitBash) { Ok "Git Bash: $gitBash" } else { Warn2 'O winget nao concluiu a instalacao do Git; instale-o manualmente.' }
            } else {
                Warn2 'winget nao disponivel nesta maquina; instale o Git manualmente.'
            }
        }
    }

    # --- 3. dry-run: so descreve
    if ($dry) {
        if ($kind -in 'url', 'zipurl') {
            Plan "baixaria os arquivos de $loc (nada e baixado em dry-run)"
        } else {
            Plan "copiaria os arquivos de $loc"
        }
        Plan "gravaria commitia (LF), commitia.cmd (CRLF), LICENSE e .commitia-install.json em $InstallDir"
        if ($touchEnv) {
            Plan "adicionaria $InstallDir ao PATH do usuario ($EnvRegistryKey)"
            if ($gitBash) { Plan "definiria COMMITIA_GIT_BASH=$gitBash (se ainda nao existir um valor valido)" }
        } else {
            Plan 'PATH e variaveis nao seriam alterados (-NoPath)'
        }
        if ($prevVersion) { Plan "versao instalada hoje: $prevVersion" }
        return
    }

    # --- 4. obter os arquivos
    $tmpRoot = $null
    $sums = $null
    $verified = $false
    $remote = ($kind -in 'url', 'zipurl')
    $binRaw = $null; $cmdRaw = $null; $licRaw = $null
    try {
        if ($kind -eq 'zip' -or $kind -eq 'zipurl') {
            $tmpRoot = Join-Path ([IO.Path]::GetTempPath()) ('commitia-install-' + [Guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Force -Path $tmpRoot | Out-Null
            if ($kind -eq 'zipurl') {
                Step "Baixando $loc"
                $zipBytes = Get-RemoteBytes $loc
                $baseUrl = $loc.Substring(0, $loc.LastIndexOf('/'))
                $sumsBytes = Get-RemoteBytes ($baseUrl + '/SHA256SUMS') $true
                $zipName = ($loc -replace '\?.*$', '').Split('/')[-1]
            } else {
                $zipBytes = [IO.File]::ReadAllBytes($loc)
                $sumsBytes = Read-OptionalFile (Join-Path (Split-Path $loc -Parent) 'SHA256SUMS')
                $zipName = Split-Path $loc -Leaf
            }
            if ($sumsBytes) { $sums = ConvertFrom-Sums ([Text.Encoding]::UTF8.GetString($sumsBytes)) }
            if (Confirm-Hash $sums @($zipName) $zipBytes $null) { $verified = $true }
            $zipFile = Join-Path $tmpRoot 'pacote.zip'
            [IO.File]::WriteAllBytes($zipFile, $zipBytes)
            $extract = Join-Path $tmpRoot 'conteudo'
            Expand-ZipSafe $zipFile $extract
            $kind = 'dir'
            $loc = $extract
            $sums = $null   # o hash do pacote ja foi conferido; o conteudo nao tem SHA256SUMS proprio
        }

        if ($kind -eq 'dir') {
            $binPath = @((Join-Path $loc 'bin\commitia'), (Join-Path $loc 'commitia')) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
            $cmdPath = @((Join-Path $loc 'commitia.cmd'), (Join-Path $loc 'installer\commitia.cmd')) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
            if (-not $binPath) { throw "bin\commitia nao encontrado em $loc" }
            if (-not $cmdPath) { throw "commitia.cmd (ou installer\commitia.cmd) nao encontrado em $loc" }
            $binRaw = [IO.File]::ReadAllBytes($binPath)
            $cmdRaw = [IO.File]::ReadAllBytes($cmdPath)
            $licRaw = Read-OptionalFile (Join-Path $loc 'LICENSE')
            $sumsBytes = Read-OptionalFile (Join-Path $loc 'SHA256SUMS')
            if ($sumsBytes) { $sums = ConvertFrom-Sums ([Text.Encoding]::UTF8.GetString($sumsBytes)) }
        } elseif ($kind -eq 'url') {
            Step "Baixando de $loc"
            $binRaw = Get-RemoteBytes "$loc/bin/commitia"
            $cmdRaw = Get-RemoteBytes "$loc/installer/commitia.cmd"
            $licRaw = Get-RemoteBytes "$loc/LICENSE" $true
            $sumsBytes = Get-RemoteBytes "$loc/SHA256SUMS" $true
            if ($sumsBytes) { $sums = ConvertFrom-Sums ([Text.Encoding]::UTF8.GetString($sumsBytes)) }
        }

        # --- 5. normalizar fins de linha (o .cmd precisa de CRLF; o bash precisa de LF) e validar
        $binLf = ConvertTo-Eol $binRaw 'LF'
        $cmdCrlf = ConvertTo-Eol $cmdRaw 'CRLF'
        $head = $latin1.GetString($binLf, 0, [Math]::Min(200, $binLf.Length))
        if ($head -notmatch '^#!') { throw 'bin/commitia nao parece um script bash (sem shebang). A origem pode ter devolvido uma pagina de erro.' }
        $vm = [regex]::Match($latin1.GetString($binLf), '(?m)^VERSION="([0-9][^"]*)"')
        if (-not $vm.Success) { throw 'bin/commitia sem a linha VERSION="x.y.z"; arquivo invalido.' }
        $newVersion = $vm.Groups[1].Value

        # --- 6. SHA256SUMS (quando houver)
        $any = $false
        if (Confirm-Hash $sums @('bin/commitia', 'commitia') $binRaw $binLf) { $any = $true }
        if (Confirm-Hash $sums @('installer/commitia.cmd', 'commitia.cmd') $cmdRaw $cmdCrlf) { $any = $true }
        if ($any) { $verified = $true }
        if (-not $verified) {
            if ($RequireChecksum) { throw 'Nao foi possivel verificar o SHA256 (-RequireChecksum): sem SHA256SUMS ou sem entrada para os arquivos.' }
            if ($remote) { Warn2 'Sem SHA256SUMS para conferir: integridade garantida apenas pelo HTTPS/origem.' }
        }

        # --- 7. gravar
        New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
        if (Get-ChildItem -LiteralPath $InstallDir -Filter 'unins*.exe' -ErrorAction SilentlyContinue) {
            Warn2 'Ja existe uma instalacao feita pelo instalador .exe nesta pasta; os arquivos serao atualizados no lugar.'
        }
        Write-FileAtomic (Join-Path $InstallDir 'commitia') $binLf
        Write-FileAtomic (Join-Path $InstallDir 'commitia.cmd') $cmdCrlf
        if ($licRaw) { Write-FileAtomic (Join-Path $InstallDir 'LICENSE') $licRaw }
        if ($PSCommandPath -and (Test-Path -LiteralPath $PSCommandPath) -and ((Split-Path $PSCommandPath -Parent) -ne $InstallDir)) {
            Write-FileAtomic (Join-Path $InstallDir 'install.ps1') ([IO.File]::ReadAllBytes($PSCommandPath))
        }
        try { Unblock-File -LiteralPath (Join-Path $InstallDir 'commitia.cmd') -ErrorAction SilentlyContinue } catch { }
    } finally {
        if ($tmpRoot) { Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    if ($prevVersion -and $prevVersion -ne $newVersion) { Ok "Atualizado: $prevVersion -> $newVersion" }
    elseif ($prevVersion) { Ok "Reinstalado: CommitIA $newVersion" }
    else { Ok "Instalado: CommitIA $newVersion" }

    # --- 8. PATH e COMMITIA_GIT_BASH (usuario)
    $pathAdded = $false
    $gitBashSet = $false
    $oldMarker = Read-Marker
    if ($oldMarker) {
        if ($oldMarker.gitBashSet) { $gitBashSet = $true }   # mantem a posse entre reinstalacoes
    }
    if ($touchEnv) {
        $pathAdded = Add-ToUserPath $InstallDir
        if ($pathAdded) { Ok 'Adicionado ao PATH do usuario' } else { Ok 'Ja estava no PATH do usuario' }
        if ($gitBash) {
            $current = [string](Get-UserEnvRaw 'COMMITIA_GIT_BASH')
            if (-not $current -or -not (Test-Path -LiteralPath $current -PathType Leaf)) {
                Set-UserEnvRaw 'COMMITIA_GIT_BASH' $gitBash 'String'
                $gitBashSet = $true
                Ok "COMMITIA_GIT_BASH=$gitBash"
            }
        }
        Send-EnvChange
        if ($realEnv) {
            # Vale na sessao atual quando o script roda via iex/scriptblock (com -File e um processo filho)
            if (($env:Path -split ';' | ForEach-Object { Format-PathEntry $_ }) -inotcontains (Format-PathEntry $InstallDir)) { $env:Path = $env:Path.TrimEnd(';') + ';' + $InstallDir }
            if ($gitBash -and -not $env:COMMITIA_GIT_BASH) { $env:COMMITIA_GIT_BASH = $gitBash }
        }
    } else {
        Say '  PATH e variaveis de ambiente nao foram alterados (-NoPath).'
    }

    $info = [ordered]@{
        version     = $newVersion
        installedAt = (Get-Date).ToString('s')
        source      = $label
        pathAdded   = [bool]$pathAdded
        gitBashSet  = [bool]$gitBashSet
    }
    [IO.File]::WriteAllText($markerPath, ((($info | ConvertTo-Json)) + "`r`n"), (New-Object Text.UTF8Encoding($false)))

    # --- 9. verificacao final: executa o atalho instalado
    if ($gitBash) {
        $shim = Join-Path $InstallDir 'commitia.cmd'
        $oldGb = $env:COMMITIA_GIT_BASH
        try {
            $env:COMMITIA_GIT_BASH = $gitBash
            $out = (& cmd.exe /c "`"$shim`" --version" 2>&1 | Out-String).Trim()
        } finally { $env:COMMITIA_GIT_BASH = $oldGb }
        if ($out -match 'CommitIA v') { Ok "commitia --version -> $out" } else { Warn2 "commitia --version nao respondeu como esperado: $out" }
    }

    Say ''
    if ($touchEnv) { Say 'Abra um NOVO terminal e execute: commitia --version' 'Green' }
    else { Say "Execute: `"$(Join-Path $InstallDir 'commitia.cmd')`" --version" 'Green' }
    if ($mirrorBase) {
        Say "Dica: para o 'commitia --update' usar o mesmo mirror: setx COMMITIA_REPO_RAW_URL $mirrorBase" 'DarkGray'
    }
    Say 'Desinstalar: install.ps1 -Uninstall' 'DarkGray'
}

try {
    Invoke-CommitiaInstall
} catch {
    Write-Host ('ERRO: ' + $_.Exception.Message) -ForegroundColor Red
    if ($PSCommandPath) { exit 1 } else { throw }
} finally {
    Remove-Item -LiteralPath Function:\Invoke-CommitiaInstall -ErrorAction SilentlyContinue
}
