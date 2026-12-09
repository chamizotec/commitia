<#
.SYNOPSIS
Testa install.ps1, o ZIP portatil e o atalho commitia.cmd (Windows PowerShell 5.1 e PowerShell 7).

.DESCRIPTION
Nao altera o PATH nem as variaveis reais do usuario: usa pastas temporarias, -NoPath e uma
chave de registro de sandbox (-EnvRegistryKey) para exercitar a logica de PATH. No fim confere
que HKCU:\Environment continua igual. Requer o Git para Windows (Git Bash).

Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File packaging\test-install.ps1
      pwsh -NoProfile -File packaging\test-install.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$hostExe = (Get-Process -Id $PID).Path
$hostName = "PowerShell $($PSVersionTable.PSVersion)"
$work = Join-Path ([IO.Path]::GetTempPath()) ('commitia-test-' + [Guid]::NewGuid().ToString('N'))
$sandboxKey = 'HKCU:\Software\CommitIA-Test-' + [Guid]::NewGuid().ToString('N') + '\Environment'
$script:fail = 0
$script:pass = 0

function Assert([bool]$Cond, [string]$Msg) {
    if ($Cond) { $script:pass++; Write-Host "  ok   $Msg" -ForegroundColor Green }
    else { $script:fail++; Write-Host "  FAIL $Msg" -ForegroundColor Red }
}

function Invoke-Host([string[]]$HostArgs) {
    # Executa em um processo filho do mesmo PowerShell; devolve saida e codigo de saida
    $out = & $hostExe -NoProfile -ExecutionPolicy Bypass @HostArgs 2>&1 | Out-String
    return [pscustomobject]@{ Out = $out; Code = $LASTEXITCODE }
}

function Invoke-Install([string[]]$InstallArgs) {
    return Invoke-Host (@('-File', (Join-Path $repo 'install.ps1')) + $InstallArgs)
}

function Get-RealEnvSnapshot {
    $k = Get-Item -LiteralPath 'HKCU:\Environment'
    return ('PATH=' + $k.GetValue('Path', '', 'DoNotExpandEnvironmentNames') + '|GB=' + $k.GetValue('COMMITIA_GIT_BASH', '', 'DoNotExpandEnvironmentNames'))
}

function Test-CrOnlyBeforeLf([byte[]]$B) {
    for ($i = 0; $i -lt $B.Length; $i++) {
        if ($B[$i] -eq 13 -and ($i + 1 -ge $B.Length -or $B[$i + 1] -ne 10)) { return $false }
        if ($B[$i] -eq 10 -and ($i -eq 0 -or $B[$i - 1] -ne 13)) { return $false }
    }
    return $true
}

function Get-ShimVersion([string]$Cmd) {
    return ((& cmd.exe /c "`"$Cmd`" --version" 2>&1) | Out-String).Trim()
}

$gitBash = $null
foreach ($p in @("$env:ProgramFiles\Git\bin\bash.exe", "$env:LOCALAPPDATA\Programs\Git\bin\bash.exe")) { if (Test-Path $p) { $gitBash = $p; break } }
if (-not $gitBash) { $g = Get-Command git.exe -ErrorAction SilentlyContinue; if ($g) { $gitBash = Join-Path (Split-Path (Split-Path $g.Source)) 'bin\bash.exe' } }
if (-not $gitBash -or -not (Test-Path $gitBash)) { throw 'Git Bash nao encontrado: instale o Git para Windows para rodar estes testes.' }
$repoVersion = [regex]::Match([IO.File]::ReadAllText((Join-Path $repo 'bin\commitia')), '(?m)^VERSION="([^"]+)"').Groups[1].Value

Write-Host "== Testes de instalacao no Windows ($hostName) ==" -ForegroundColor Cyan
Write-Host "   repo: $repo   versao: $repoVersion   bash: $gitBash"
$before = Get-RealEnvSnapshot
New-Item -ItemType Directory -Force -Path $work | Out-Null

try {
    # ---- 1. instalar de uma pasta (repo) com -NoPath
    Write-Host '[1] install.ps1 -Source <repo> -NoPath' -ForegroundColor Cyan
    $d1 = Join-Path $work 'inst1'
    $r = Invoke-Install @('-Source', $repo, '-InstallDir', $d1, '-NoPath')
    Assert ($r.Code -eq 0) "codigo de saida 0 (obtido $($r.Code))"
    Assert ((Test-Path "$d1\commitia") -and (Test-Path "$d1\commitia.cmd")) 'commitia e commitia.cmd copiados'
    $binB = [IO.File]::ReadAllBytes("$d1\commitia")
    Assert (-not ($binB -contains 13)) 'bin/commitia instalado sem nenhum CR (LF puro)'
    Assert ((Test-CrOnlyBeforeLf ([IO.File]::ReadAllBytes("$d1\commitia.cmd")))) 'commitia.cmd instalado com CRLF em todas as linhas'
    Assert ($binB[0] -eq 0x23 -and $binB[1] -eq 0x21) 'bin/commitia comeca com shebang (sem BOM)'
    Assert ((Get-ShimVersion "$d1\commitia.cmd") -eq "CommitIA v$repoVersion") "commitia.cmd --version -> CommitIA v$repoVersion"
    Assert (Test-Path "$d1\.commitia-install.json") 'marcador de instalacao gravado'

    # ---- 2. idempotencia (reinstalar) e dry-run
    Write-Host '[2] reinstalar (idempotente), -DryRun e -WhatIf' -ForegroundColor Cyan
    $r = Invoke-Install @('-Source', $repo, '-InstallDir', $d1, '-NoPath')
    Assert ($r.Code -eq 0 -and $r.Out -match 'Reinstalado') 'reinstalar funciona e informa "Reinstalado"'
    $d2 = Join-Path $work 'inst-dry'
    $r = Invoke-Install @('-Source', $repo, '-InstallDir', $d2, '-DryRun')
    Assert ($r.Code -eq 0 -and $r.Out -match 'dry-run') '-DryRun descreve as acoes'
    Assert (-not (Test-Path $d2)) '-DryRun nao cria arquivos'
    $r = Invoke-Install @('-Source', $repo, '-InstallDir', $d2, '-WhatIf')
    Assert ($r.Code -eq 0 -and -not (Test-Path $d2)) '-WhatIf nao cria arquivos'

    # ---- 3. PATH/COMMITIA_GIT_BASH em chave de sandbox (nao toca o registro real)
    Write-Host '[3] PATH e COMMITIA_GIT_BASH (chave de registro de sandbox)' -ForegroundColor Cyan
    New-Item -Path $sandboxKey -Force | Out-Null
    Set-ItemProperty -LiteralPath $sandboxKey -Name Path -Value '%USERPROFILE%\bin;C:\existente' -Type ExpandString
    $d3 = Join-Path $work 'inst3'
    $r = Invoke-Install @('-Source', $repo, '-InstallDir', $d3, '-EnvRegistryKey', $sandboxKey)
    Assert ($r.Code -eq 0) "instalacao com PATH (codigo $($r.Code))"
    $k = Get-Item -LiteralPath $sandboxKey
    $path = $k.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
    Assert ($path -eq ('%USERPROFILE%\bin;C:\existente;' + $d3)) "entrada adicionada ao PATH preservando as existentes e a variavel %USERPROFILE% (PATH=$path)"
    Assert ($k.GetValueKind('Path') -eq 'ExpandString') 'PATH continua REG_EXPAND_SZ'
    Assert ($k.GetValue('COMMITIA_GIT_BASH') -like '*bash.exe') 'COMMITIA_GIT_BASH definido'
    $r = Invoke-Install @('-Source', $repo, '-InstallDir', $d3, '-EnvRegistryKey', $sandboxKey)
    $path2 = (Get-Item -LiteralPath $sandboxKey).GetValue('Path', '', 'DoNotExpandEnvironmentNames')
    Assert ($path2 -eq $path) 'reinstalar nao duplica o PATH'
    $r = Invoke-Install @('-Uninstall', '-InstallDir', $d3, '-EnvRegistryKey', $sandboxKey)
    $k = Get-Item -LiteralPath $sandboxKey
    Assert ($r.Code -eq 0 -and -not (Test-Path $d3)) '-Uninstall remove a pasta de instalacao'
    Assert ($k.GetValue('Path', '', 'DoNotExpandEnvironmentNames') -eq '%USERPROFILE%\bin;C:\existente') '-Uninstall remove so a entrada do commitia do PATH'
    Assert ($null -eq $k.GetValue('COMMITIA_GIT_BASH')) '-Uninstall remove COMMITIA_GIT_BASH criado pelo instalador'

    # ---- 4. -Uninstall da instalacao 1 (com -NoPath)
    Write-Host '[4] -Uninstall' -ForegroundColor Cyan
    $r = Invoke-Install @('-Uninstall', '-InstallDir', $d1, '-NoPath')
    Assert ($r.Code -eq 0 -and -not (Test-Path $d1)) '-Uninstall -NoPath remove a pasta'
    $r = Invoke-Install @('-Uninstall', '-InstallDir', $d1, '-NoPath')
    Assert ($r.Code -eq 0) '-Uninstall repetido nao falha'

    # ---- 5. finais de linha: origem com CRLF e .cmd com LF
    Write-Host '[5] origem com finais de linha trocados' -ForegroundColor Cyan
    $srcBad = Join-Path $work 'src-crlf'
    New-Item -ItemType Directory -Force -Path "$srcBad\bin", "$srcBad\installer" | Out-Null
    $txt = [IO.File]::ReadAllText((Join-Path $repo 'bin\commitia'), [Text.Encoding]::GetEncoding(28591)).Replace("`r`n", "`n")
    [IO.File]::WriteAllBytes("$srcBad\bin\commitia", [Text.Encoding]::GetEncoding(28591).GetBytes($txt.Replace("`n", "`r`n")))
    $cmdTxt = [IO.File]::ReadAllText((Join-Path $repo 'installer\commitia.cmd')).Replace("`r`n", "`n")
    [IO.File]::WriteAllBytes("$srcBad\installer\commitia.cmd", [Text.Encoding]::ASCII.GetBytes($cmdTxt))
    $d5 = Join-Path $work 'inst5'
    $r = Invoke-Install @('-Source', $srcBad, '-InstallDir', $d5, '-NoPath')
    Assert ($r.Code -eq 0 -and -not ([IO.File]::ReadAllBytes("$d5\commitia") -contains 13)) 'bin/commitia com CRLF na origem fica LF na instalacao'
    Assert (Test-CrOnlyBeforeLf ([IO.File]::ReadAllBytes("$d5\commitia.cmd"))) 'commitia.cmd com LF na origem fica CRLF na instalacao'
    Assert ((Get-ShimVersion "$d5\commitia.cmd") -eq "CommitIA v$repoVersion") 'instalacao normalizada executa'

    # ---- 6. SHA256SUMS
    Write-Host '[6] SHA256SUMS' -ForegroundColor Cyan
    $srcSum = Join-Path $work 'src-sums'
    New-Item -ItemType Directory -Force -Path "$srcSum\bin", "$srcSum\installer" | Out-Null
    Copy-Item (Join-Path $repo 'bin\commitia') "$srcSum\bin\commitia"
    Copy-Item (Join-Path $repo 'installer\commitia.cmd') "$srcSum\installer\commitia.cmd"
    $h = (Get-FileHash "$srcSum\bin\commitia" -Algorithm SHA256).Hash.ToLower()
    $hc = (Get-FileHash "$srcSum\installer\commitia.cmd" -Algorithm SHA256).Hash.ToLower()
    [IO.File]::WriteAllText("$srcSum\SHA256SUMS", "$h  bin/commitia`n$hc  installer/commitia.cmd`n")
    $r = Invoke-Install @('-Source', $srcSum, '-InstallDir', (Join-Path $work 'inst6a'), '-NoPath', '-RequireChecksum')
    Assert ($r.Code -eq 0 -and $r.Out -match 'SHA256 conferido') 'SHA256SUMS correto: instala e confere'
    [IO.File]::WriteAllText("$srcSum\SHA256SUMS", ('0' * 64) + "  bin/commitia`n")
    $d6 = Join-Path $work 'inst6b'
    $r = Invoke-Install @('-Source', $srcSum, '-InstallDir', $d6, '-NoPath')
    Assert ($r.Code -ne 0 -and $r.Out -match 'SHA256 incorreto' -and -not (Test-Path "$d6\commitia")) 'SHA256SUMS incorreto: aborta sem instalar'
    Remove-Item "$srcSum\SHA256SUMS"
    $r = Invoke-Install @('-Source', $srcSum, '-InstallDir', (Join-Path $work 'inst6c'), '-NoPath', '-RequireChecksum')
    Assert ($r.Code -ne 0 -and $r.Out -match 'RequireChecksum') '-RequireChecksum sem SHA256SUMS: falha'
    $srcBadFile = Join-Path $work 'src-html'
    New-Item -ItemType Directory -Force -Path "$srcBadFile\bin" | Out-Null
    Copy-Item (Join-Path $repo 'installer\commitia.cmd') "$srcBadFile\commitia.cmd"
    [IO.File]::WriteAllText("$srcBadFile\bin\commitia", '<html>404</html>')
    $r = Invoke-Install @('-Source', $srcBadFile, '-InstallDir', (Join-Path $work 'inst6d'), '-NoPath')
    Assert ($r.Code -ne 0 -and $r.Out -match 'shebang') 'arquivo que nao e script bash (ex.: pagina de erro) e rejeitado'

    # ---- 7. ZIP portatil
    Write-Host '[7] ZIP portatil' -ForegroundColor Cyan
    $dist = Join-Path $work 'dist'
    $b = Invoke-Host @('-File', (Join-Path $repo 'packaging\build-portable.ps1'), '-OutDir', $dist)
    $zip = Join-Path $dist "commitia-$repoVersion-portable.zip"
    Assert ($b.Code -eq 0 -and (Test-Path $zip) -and (Test-Path "$dist\SHA256SUMS")) 'build-portable.ps1 gera ZIP e SHA256SUMS'
    $unz = Join-Path $work 'portable'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $unz)
    Assert ((Test-Path "$unz\bin\commitia") -and (Test-Path "$unz\commitia.cmd") -and (Test-Path "$unz\install.ps1") -and (Test-Path "$unz\README.txt")) 'ZIP contem bin/commitia, commitia.cmd, install.ps1 e README.txt'
    Assert ((Get-ShimVersion "$unz\commitia.cmd") -eq "CommitIA v$repoVersion") 'ZIP: commitia.cmd roda direto da pasta extraida (sem instalar)'
    $d7 = Join-Path $work 'inst7'
    $r = Invoke-Host @('-File', "$unz\install.ps1", '-InstallDir', $d7, '-NoPath')
    Assert ($r.Code -eq 0 -and $r.Out -match 'pasta deste script' -and (Get-ShimVersion "$d7\commitia.cmd") -eq "CommitIA v$repoVersion") 'install.ps1 de dentro do ZIP extraido instala sem -Source'
    $d7z = Join-Path $work 'inst7z'
    $r = Invoke-Install @('-Source', $zip, '-InstallDir', $d7z, '-NoPath', '-RequireChecksum')
    Assert ($r.Code -eq 0 -and $r.Out -match 'SHA256 conferido' -and (Get-ShimVersion "$d7z\commitia.cmd") -eq "CommitIA v$repoVersion") '-Source <zip> confere o SHA256SUMS ao lado e instala'
    $zipBad = Join-Path $work 'zipbad'
    New-Item -ItemType Directory -Force -Path $zipBad | Out-Null
    Copy-Item $zip $zipBad
    Copy-Item "$dist\SHA256SUMS" $zipBad
    $zb = Join-Path $zipBad (Split-Path $zip -Leaf)
    $fsb = [IO.File]::Open($zb, 'Append'); $fsb.WriteByte(0); $fsb.Dispose()
    $d7b = Join-Path $work 'inst7b'
    $r = Invoke-Install @('-Source', $zb, '-InstallDir', $d7b, '-NoPath')
    Assert ($r.Code -ne 0 -and $r.Out -match 'SHA256 incorreto' -and -not (Test-Path $d7b)) 'ZIP adulterado: aborta antes de extrair/instalar'

    # ---- 8. atalho a partir do clone (installer\commitia.cmd com ..\bin\commitia)
    Write-Host '[8] atalho no clone do repositorio' -ForegroundColor Cyan
    Assert ((Get-ShimVersion (Join-Path $repo 'installer\commitia.cmd')) -eq "CommitIA v$repoVersion") 'installer\commitia.cmd acha ..\bin\commitia'

    # ---- 9. origem por URL (servidor HTTP local): layout do repositorio e ZIP de release
    Write-Host '[9] origem por URL (HTTP local)' -ForegroundColor Cyan
    $srv = Join-Path $work 'srv'
    New-Item -ItemType Directory -Force -Path "$srv\bin", "$srv\installer", "$srv\rel" | Out-Null
    Copy-Item (Join-Path $repo 'bin\commitia') "$srv\bin\commitia"
    Copy-Item (Join-Path $repo 'installer\commitia.cmd') "$srv\installer\commitia.cmd"
    Copy-Item (Join-Path $repo 'LICENSE') "$srv\LICENSE"
    $hs = (Get-FileHash "$srv\bin\commitia" -Algorithm SHA256).Hash.ToLower()
    [IO.File]::WriteAllText("$srv\SHA256SUMS", "$hs  bin/commitia`n")
    Copy-Item $zip "$srv\rel\"
    Copy-Item "$dist\SHA256SUMS" "$srv\rel\"
    $port = Get-Random -Minimum 20000 -Maximum 40000
    $job = Start-Job -ArgumentList $srv, $port -ScriptBlock {
        param($root, $port)
        $l = New-Object Net.HttpListener
        $l.Prefixes.Add("http://localhost:$port/")
        $l.Start()
        while ($l.IsListening) {
            $c = $l.GetContext()
            $f = Join-Path $root ($c.Request.Url.AbsolutePath.TrimStart('/').Replace('/', '\'))
            if (Test-Path -LiteralPath $f -PathType Leaf) {
                $b = [IO.File]::ReadAllBytes($f)
                $c.Response.ContentLength64 = $b.Length
                $c.Response.OutputStream.Write($b, 0, $b.Length)
            } else { $c.Response.StatusCode = 404 }
            $c.Response.Close()
        }
    }
    try {
        $up = $false
        for ($i = 0; $i -lt 40 -and -not $up; $i++) {
            try { Invoke-WebRequest "http://localhost:$port/bin/commitia" -UseBasicParsing -OutFile (Join-Path $work 'probe') | Out-Null; $up = $true } catch { Start-Sleep -Milliseconds 250 }
        }
        Assert $up 'servidor HTTP local iniciado'
        if ($up) {
            $d9 = Join-Path $work 'inst9'
            $r = Invoke-Install @('-Source', "http://localhost:$port", '-InstallDir', $d9, '-NoPath')
            Assert ($r.Code -eq 0 -and $r.Out -match 'SHA256 conferido' -and $r.Out -match 'COMMITIA_REPO_RAW_URL' -and (Get-ShimVersion "$d9\commitia.cmd") -eq "CommitIA v$repoVersion") '-Source <URL base>: baixa, confere SHA256SUMS e instala'
            $d9z = Join-Path $work 'inst9z'
            $r = Invoke-Install @('-Source', "http://localhost:$port/rel/$(Split-Path $zip -Leaf)", '-InstallDir', $d9z, '-NoPath', '-RequireChecksum')
            Assert ($r.Code -eq 0 -and $r.Out -match 'SHA256 conferido' -and (Get-ShimVersion "$d9z\commitia.cmd") -eq "CommitIA v$repoVersion") '-Source <URL .zip>: baixa o ZIP, confere SHA256SUMS e instala'
            $d9n = Join-Path $work 'inst9n'
            $r = Invoke-Install @('-Source', "http://localhost:$port/nao-existe", '-InstallDir', $d9n, '-NoPath')
            Assert ($r.Code -ne 0 -and $r.Out -match 'Falha ao baixar' -and -not (Test-Path $d9n)) 'URL inexistente: erro claro, nada instalado'
        }
    } finally {
        Stop-Job $job -ErrorAction SilentlyContinue
        Remove-Job $job -Force -ErrorAction SilentlyContinue
    }

    # ---- 10. modo irm | iex / scriptblock (sem arquivo: $PSCommandPath vazio)
    Write-Host '[10] execucao via scriptblock e Invoke-Expression' -ForegroundColor Cyan
    $d10 = Join-Path $work 'inst10'
    $ps1 = (Join-Path $repo 'install.ps1')
    $cmd10 = "& ([scriptblock]::Create((Get-Content -Raw -LiteralPath '$ps1'))) -Source '$repo' -InstallDir '$d10' -NoPath"
    $r = Invoke-Host @('-Command', $cmd10)
    Assert ($r.Code -eq 0 -and (Test-Path "$d10\commitia.cmd")) '& ([scriptblock]::Create(...)) -Source ... funciona'
    # Invoke-Expression nao aceita parametros: troca os padroes do param() por valores seguros em uma copia
    $d10i = Join-Path $work 'inst10i'
    $safe = [IO.File]::ReadAllText($ps1)
    $safe = $safe.Replace('[string]$InstallDir = (Join-Path $env:LOCALAPPDATA ''commitia''),', "[string]`$InstallDir = '$d10i',")
    $safe = $safe.Replace('[string]$Source,', "[string]`$Source = '$repo',")
    $safe = $safe.Replace('[switch]$NoPath,', '[switch]$NoPath = $true,')
    $safeFile = Join-Path $work 'install-safe.ps1'
    [IO.File]::WriteAllText($safeFile, $safe)
    $r = Invoke-Host @('-Command', "Get-Content -Raw -LiteralPath '$safeFile' | Invoke-Expression")
    Assert ($r.Code -eq 0 -and (Test-Path "$d10i\commitia.cmd")) 'Get-Content | Invoke-Expression (como irm | iex) instala'
    Assert ($r.Out -notmatch 'ERRO') 'iex sem erros'
}
finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    $root = Split-Path $sandboxKey -Parent
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}

Assert ((Get-RealEnvSnapshot) -eq $before) 'PATH/COMMITIA_GIT_BASH reais do usuario nao foram alterados'
Write-Host ''
Write-Host "Resultado ($hostName): $script:pass ok, $script:fail falha(s)" -ForegroundColor $(if ($script:fail) { 'Red' } else { 'Green' })
if ($script:fail) { exit 1 }
