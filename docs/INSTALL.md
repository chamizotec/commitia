# 📦 Guia de Instalação Detalhado

Este guia fornece instruções detalhadas para instalar o CommitIA em diferentes sistemas operacionais.

## Pré-requisitos

### Obrigatórios

- **Git** (versão 2.0 ou superior)
- **Bash** (versão 4.0 ou superior)

### Provedor de IA (pelo menos um)

Você precisa de pelo menos um provedor de IA configurado:

#### Opção 1: amp CLI (Recomendado)

O amp CLI é o provedor padrão e mais fácil de configurar.

```bash
# Instale seguindo as instruções em:
# https://ampcode.com
```

#### Opção 2: OpenAI

```bash
# Configure sua API key
export OPENAI_API_KEY="sk-sua-chave-aqui"

# Adicione ao seu ~/.bashrc ou ~/.zshrc para persistir
echo 'export OPENAI_API_KEY="sk-sua-chave-aqui"' >> ~/.bashrc
```

#### Opção 3: Ollama (Local, gratuito)

```bash
# macOS
brew install ollama

# Linux
curl -fsSL https://ollama.ai/install.sh | sh

# Baixe um modelo
ollama pull codellama
```

#### Opção 4: CLIs de IA (Cursor, Copilot, Claude Code, Codex, Gemini CLI)

Cada CLI é um provedor (`cursor`, `copilot`, `claude`, `codex`, `gemini-cli`). Instale e faça login uma vez:

```bash
# Cursor
curl https://cursor.com/install -fsS | bash
cursor-agent login

# GitHub Copilot
npm install -g @github/copilot
copilot login

# Claude Code
npm install -g @anthropic-ai/claude-code
claude auth login

# Codex
npm install -g @openai/codex
codex login

# Gemini CLI (o login pessoal com conta Google foi descontinuado; use API key)
npm install -g @google/gemini-cli
export GEMINI_API_KEY="sua-chave"  # https://aistudio.google.com/apikey
```

Depois use, por exemplo: `commitia --provider claude`.

## Instalação

### macOS / Linux

#### Instalação Rápida

```bash
curl -fsSL https://raw.githubusercontent.com/chamizotec/commitia/main/install.sh | bash
```

#### Instalação Manual

```bash
# Clone o repositório
git clone https://github.com/chamizotec/commitia.git
cd commitia

# Execute o instalador
./install.sh
```

#### Instalação Personalizada

```bash
# Instalar em diretório customizado
COMMITIA_INSTALL_DIR=/usr/local/bin ./install.sh
```

### Windows (PowerShell / CMD, sem WSL)

O CommitIA roda no Windows puro usando o Git Bash que vem com o [Git para Windows](https://git-scm.com/download/win). Um pequeno atalho (`installer/commitia.cmd`) chama o mesmo script bash (`bin/commitia`), então o comando `commitia` funciona igual no PowerShell, no CMD e no Git Bash. Há **uma única base de código**: todas as formas abaixo instalam/usam o mesmo `bin/commitia` e o mesmo `commitia.cmd`.

Algumas empresas bloqueiam a execução de `.exe` baixados e sem assinatura digital. Por isso o instalador `.exe` **não é a única opção**: escolha a forma que combina com o seu ambiente.

#### Qual forma escolher?

| Forma                                  | Executa `.exe`?                   | Precisa de admin? | O que precisa baixar                      | Como atualizar                                   | Quando usar                                                                                      |
| -------------------------------------- | --------------------------------- | ----------------- | ----------------------------------------- | ------------------------------------------------ | ------------------------------------------------------------------------------------------------ |
| **Instalador `.exe`** (`commitia-setup.exe`) | Sim (hoje **sem assinatura**) | Não               | `commitia-setup.exe` (release)            | Rodar o novo `.exe` ou `commitia --update`       | Máquina pessoal ou sem política contra `.exe`; quer o clique-clique e a entrada em "Aplicativos". |
| **Script PowerShell** (`install.ps1`)  | **Não**                           | Não               | Só texto (`install.ps1` + 2 arquivos)     | Rodar `install.ps1` de novo ou `commitia --update` | **Ambiente corporativo restrito** que permite PowerShell: script legível, auditável, com SHA256.  |
| **ZIP portátil**                       | **Não**                           | Não               | `commitia-<versão>-portable.zip`          | Baixar o ZIP novo (e `install.ps1`, se instalou) | Empresas que só aprovam arquivos de um **repositório interno**; máquina sem internet; sem PowerShell script (use o `.cmd` direto). |
| **Scoop** (`scoop/commitia.json`)      | **Não**                           | Não               | Manifest + ZIP portátil                   | `scoop update commitia`                          | Você já usa o Scoop.                                                                             |
| **winget** (`packaging/winget/`)       | Sim (o instalador `.exe`, do repositório vetado do winget) | Não (escopo usuário) | Manifest → `commitia-setup.exe` | `winget upgrade chamizotec.CommitIA`             | winget liberado e o `.exe` aceito via repositório winget. **A publicar** (veja abaixo).          |
| **Clone do Git**                       | **Não**                           | Não               | `git clone`                               | `git pull`                                       | Desenvolvedores/contribuidores; nada é copiado, o PATH aponta para o clone.                      |
| **Git Bash / WSL** (`install.sh`)      | **Não**                           | Não               | Só `curl` (já vem no Git Bash/WSL)        | `commitia --update`                              | Você só usa o commitia **dentro** do Git Bash ou do WSL (não funciona no PowerShell/CMD).        |

Em todas, o único requisito é o Git para Windows (Git Bash). Nenhuma exige administrador para o CommitIA (instalar o Git pode exigir).

#### Instalador `.exe`

1. Instale o [Inno Setup 6 ou superior](https://jrsoftware.org/isinfo.php) (só para gerar o instalador; quem baixa da release não precisa).
2. Gere o instalador (a versão sai de `VERSION` em `bin/commitia`):

   ```powershell
   & "C:\Program Files\Inno Setup 7\ISCC.exe" /DAppVersion=1.0.20 installer\commitia.iss
   ```

   (o caminho muda conforme a versão instalada, ex.: `Inno Setup 6`). O resultado fica em `dist\commitia-setup.exe`. A release no GitHub já traz o `commitia-setup.exe` pronto.
3. Execute `dist\commitia-setup.exe`. Ele instala em `%LOCALAPPDATA%\commitia`, adiciona a pasta ao PATH do usuário e grava `COMMITIA_GIT_BASH`. Se o Git não existir, oferece instalar com o `winget`.
4. Abra um **novo** terminal e teste:

   ```powershell
   commitia --version
   commitia --config provider copilot
   ```

> O `.exe` ainda **não é assinado** (veja [SIGNING.md](SIGNING.md)). Se a sua empresa bloqueia executáveis não assinados, use uma das formas abaixo.

#### Script PowerShell (`install.ps1`), sem `.exe`

O [`install.ps1`](../install.ps1) é PowerShell puro, em texto legível e ASCII (dá para auditar em um minuto). Ele **não baixa nem executa nenhum `.exe`**, não exige administrador e instala só para o seu usuário:

- copia `commitia` (LF) e `commitia.cmd` (CRLF) para `%LOCALAPPDATA%\commitia` (os finais de linha são normalizados, mesmo que o download venha diferente);
- adiciona a pasta ao **PATH do usuário** (HKCU, preservando as entradas existentes) e define `COMMITIA_GIT_BASH` se achar o Git Bash;
- verifica o **SHA256** quando há um `SHA256SUMS` (nas releases há sempre);
- se o Git não existir, avisa e sugere `winget install --id Git.Git -e --source winget` (só instala sozinho com `-InstallGit`);
- é **idempotente**: rodar de novo atualiza/reinstala.

Rodando (a partir de um clone ou do ZIP portátil extraído, ele instala a própria pasta; senão baixa do GitHub):

```powershell
# Recomendado: -ExecutionPolicy Bypass vale só para este processo (não muda a política da máquina)
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1

# Direto da internet (equivalente ao curl | bash); em geral não passa pela ExecutionPolicy
irm https://raw.githubusercontent.com/chamizotec/commitia/main/install.ps1 | iex

# Com parâmetros, via scriptblock (o iex não aceita parâmetros)
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/chamizotec/commitia/main/install.ps1))) -Version 1.0.20
```

| Parâmetro          | Efeito                                                                                                          |
| ------------------ | --------------------------------------------------------------------------------------------------------------- |
| `-Version 1.0.20`  | Baixa o ZIP portátil dessa release e confere o `SHA256SUMS` da release                                          |
| `-Ref <ref>`       | Baixa os arquivos de uma branch, tag ou commit do GitHub (padrão: `main`)                                       |
| `-Source <origem>` | Pasta local (clone ou ZIP extraído), arquivo/URL `.zip`, ou **URL base** com o layout do repositório (`<base>/bin/commitia`, `<base>/installer/commitia.cmd`): mirror interno |
| `-InstallDir`      | Pasta de instalação (padrão `%LOCALAPPDATA%\commitia`)                                                          |
| `-NoPath`          | Só copia os arquivos; não mexe no PATH nem em variáveis de ambiente                                             |
| `-InstallGit`      | Se faltar o Git, instala com `winget` (sem este parâmetro, só avisa)                                            |
| `-RequireChecksum` | Falha se não for possível verificar o SHA256 (sem `SHA256SUMS` ou sem entrada para o arquivo)                   |
| `-DryRun` / `-WhatIf` | Mostra o que faria, sem alterar nada (e sem baixar)                                                          |
| `-Uninstall`       | Remove os arquivos, a entrada do PATH e o `COMMITIA_GIT_BASH` criado por ele (mantém `~/.commitiarc`)          |

Funciona no Windows PowerShell 5.1 (o que vem no Windows) e no PowerShell 7+.

**Política de execução (ExecutionPolicy) e bloqueios:**

- Se aparecer "a execução de scripts foi desabilitada", use `powershell -ExecutionPolicy Bypass -File .\install.ps1` (vale só para aquele processo) ou `irm ... | iex`.
- Se a política vem de **GPO** (`MachinePolicy`/`UserPolicy`), o `-ExecutionPolicy Bypass` é ignorado. Nesse caso use o **ZIP portátil sem instalar**: o `commitia.cmd` é um arquivo `.cmd`, não um script PowerShell, e funciona direto da pasta extraída.
- Script baixado pelo navegador pode ficar marcado como "da internet": `Unblock-File .\install.ps1` (ou `Get-ChildItem -Recurse . | Unblock-File` para o ZIP inteiro).
- Em modo de linguagem restrito (Constrained Language Mode) o `install.ps1` não roda; use o ZIP portátil e copie/adicione a pasta ao PATH manualmente.
- Atrás de proxy corporativo o script usa as credenciais do Windows; se a rede bloquear o GitHub, use o ZIP/mirror interno (`-Source`).

**Mirror interno** (empresas que só liberam um repositório próprio): publique `bin/commitia`, `installer/commitia.cmd`, `LICENSE` e um `SHA256SUMS` (gere com `sha256sum bin/commitia installer/commitia.cmd > SHA256SUMS`) em um servidor/compartilhamento interno e instale com:

```powershell
.\install.ps1 -Source https://repo.interno/commitia -RequireChecksum
setx COMMITIA_REPO_RAW_URL https://repo.interno/commitia   # para o commitia --update usar o mesmo mirror
```

#### ZIP portátil

A release traz `commitia-<versão>-portable.zip` (e o `SHA256SUMS`) com `bin/commitia`, `commitia.cmd`, `install.ps1` e um `README.txt`. É o pacote para quem **só pode aprovar arquivos de um repositório interno**.

```powershell
# 1. Confira o hash (compare com a linha do ZIP no SHA256SUMS da release)
Get-FileHash .\commitia-1.0.20-portable.zip -Algorithm SHA256

# 2. Extraia (se baixou pelo navegador: Unblock-File no ZIP antes de extrair)
Expand-Archive .\commitia-1.0.20-portable.zip -DestinationPath C:\Ferramentas\commitia

# 3a. Usar direto, sem instalar
C:\Ferramentas\commitia\commitia.cmd --version      # ou adicione a pasta ao PATH

# 3b. ou instalar para o usuário (PATH + COMMITIA_GIT_BASH)
powershell -ExecutionPolicy Bypass -File C:\Ferramentas\commitia\install.ps1
```

O ZIP é reprodutível: `packaging/build-portable.ps1` gera sempre o mesmo ZIP para o mesmo código.

#### Scoop

O manifest está em [`scoop/commitia.json`](../scoop/commitia.json) (instala o ZIP portátil e expõe `commitia.cmd`; não executa nenhum `.exe`). Enquanto não houver um bucket:

```powershell
scoop install https://raw.githubusercontent.com/chamizotec/commitia/main/scoop/commitia.json
```

**Como publicar:** (1) crie uma release `vX.Y.Z` (o workflow anexa o ZIP e o `SHA256SUMS`); (2) atualize `version`, `url` e `hash` do manifest (o `hash` é a linha do ZIP no `SHA256SUMS`; com o bucket, `checkver -u` faz isso pelo bloco `autoupdate`); (3) para um bucket próprio, crie um repositório (ex.: `chamizotec/scoop-commitia`) com o JSON em `bucket/commitia.json`; os usuários rodam `scoop bucket add commitia https://github.com/chamizotec/scoop-commitia` e `scoop install commitia`. Ou envie o manifest ao bucket `extras`. O `hash` no repositório está zerado de propósito (a release ainda não existe): preencha antes de publicar.

O Scoop é quem atualiza o pacote (`scoop update commitia`); se preferir, desligue a checagem automática do commitia com `COMMITIA_SKIP_UPDATE_CHECK=true`. O Git não é instalado como dependência (para não duplicar um Git já aprovado); o atalho acha o Git do Scoop (`scoop install git`) automaticamente.

#### winget

O modelo está em [`packaging/winget/`](../packaging/winget/) (manifest `inno` apontando para o `commitia-setup.exe` da release, com `Git.Git` como dependência). Instruções de publicação e validação em [`packaging/winget/README.md`](../packaging/winget/README.md). Observação: o winget não consegue expor um `.cmd` como comando "portable", por isso o manifest usa o instalador. **Não foi publicado**: é preciso preencher `InstallerSha256` e abrir o PR no `microsoft/winget-pkgs`.

#### Usar direto do clone Git (sem instalar nada)

```powershell
git clone https://github.com/chamizotec/commitia.git C:\src\commitia

# Sessão atual: o atalho installer\commitia.cmd acha ..\bin\commitia sozinho
$env:Path += ';C:\src\commitia\installer'
commitia --version
```

Para deixar permanente, adicione `C:\src\commitia\installer` ao PATH do usuário em **Editar as variáveis de ambiente da conta** (`rundll32 sysdm.cpl,EditEnvironmentVariables`), ou rode `.\install.ps1` de dentro do clone (copia os arquivos para `%LOCALAPPDATA%\commitia`). Para atualizar: `git pull`. Num clone o commitia nunca se sobrescreve sozinho (só avisa que há versão nova). No Git Bash você também pode apontar um alias direto para o script: `alias commitia='/c/src/commitia/bin/commitia'`.

#### Atualização e compatibilidade com `commitia --update`

O commitia confere e baixa novas versões de `COMMITIA_REPO_RAW_URL` (padrão: o `main` do GitHub, só o arquivo `bin/commitia`, sem SHA256). Compatibilidade por forma:

| Forma                         | Atualização automática (pergunta ao commitar)                              | `commitia --update` manual                                                                 |
| ----------------------------- | -------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| `.exe` / `install.ps1`        | Substitui o `commitia` da pasta instalada (o `.cmd` não é trocado)         | Funciona (acha o `commitia` pelo PATH no Git Bash)                                         |
| ZIP portátil (sem instalar)   | Substitui `bin\commitia` da pasta extraída (se for gravável)               | **Limitação:** só o `.cmd` está no PATH, o manual não acha o script e grava em `~/.local/bin/commitia`. Use a automática, ou baixe o ZIP novo / rode `install.ps1` |
| Clone do Git                  | Não se sobrescreve: só informa (`git pull`)                                | Mesma limitação do ZIP: prefira `git pull`                                                 |
| Scoop / winget                | Funciona, mas o gerenciador também atualiza: prefira `scoop update` / `winget upgrade` e `COMMITIA_SKIP_UPDATE_CHECK=true` | Idem                                    |

Em ambiente sem acesso ao GitHub, use `COMMITIA_SKIP_UPDATE_CHECK=true` (e atualize pelo ZIP/mirror) ou aponte `COMMITIA_REPO_RAW_URL` para o mirror interno. Para trazer também um `commitia.cmd` novo, rode o `install.ps1` da nova versão.

Para rodar os testes no Windows: `& "C:\Program Files\Git\bin\bash.exe" tests/run_tests.sh`. Os testes das formas de instalação do Windows ficam em `packaging\test-install.ps1` (`powershell -ExecutionPolicy Bypass -File packaging\test-install.ps1`; também com `pwsh`). Eles usam pastas temporárias e não alteram o seu PATH.

> `bash.exe` em `C:\Windows\System32` é o WSL e não é usado. O atalho procura sempre o Git Bash (ou o caminho em `COMMITIA_GIT_BASH`; também reconhece Git do Scoop e o Git do PATH).

O arquivo de configuração global fica em `%USERPROFILE%\.commitiarc` (o mesmo `~/.commitiarc` do Git Bash) e pode ser editado no Bloco de Notas: finais de linha CRLF são aceitos.

#### Desinstalar (Windows)

- `install.ps1`: `powershell -ExecutionPolicy Bypass -File .\install.ps1 -Uninstall` (ou o `install.ps1` copiado em `%LOCALAPPDATA%\commitia`);
- instalador `.exe`: Configurações → Aplicativos instalados → CommitIA;
- Scoop: `scoop uninstall commitia`; winget: `winget uninstall chamizotec.CommitIA`; ZIP/clone: apague a pasta e remova-a do PATH.

### Windows: somente dentro do Git Bash (`install.sh`)

Se você usa o commitia **somente dentro do Git Bash** (ou de uma distro WSL, veja a seção seguinte), o [`install.sh`](../install.sh) (o mesmo do Linux/macOS) basta: ele instala em `~/.local/bin` e não executa nenhum `.exe`.

```bash
curl -fsSL https://raw.githubusercontent.com/chamizotec/commitia/main/install.sh | bash
# ou, num clone:
./install.sh
```

No Git Bash, `~/.local/bin` precisa estar no PATH do Git Bash (veja "Configuração do PATH"). Esse comando **não** fica disponível no PowerShell/CMD (para isso use o `install.ps1`).

### Windows (WSL)

O CommitIA também funciona no Windows através do WSL (Windows Subsystem for Linux).

1. Instale o WSL:

   ```powershell
   wsl --install
   ```

2. Abra o terminal WSL e siga as instruções de instalação para Linux.

## Configuração do PATH

Se o instalador avisar que `~/.local/bin` não está no PATH:

### Bash

```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

### Zsh

```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc
```

### Fish

```fish
fish_add_path ~/.local/bin
```

## Verificando a Instalação

```bash
# Verifica se está instalado
commitia --version

# Verifica ajuda
commitia --help
```

## Configuração Inicial

Após a instalação, configure o CommitIA. O jeito mais rápido é pela linha de comando (macOS, Linux e Windows):

```bash
commitia --config provider copilot   # define o provedor de IA (global)
commitia --config                    # lista a configuração efetiva
```

Veja todas as opções em "Configuração pela linha de comando" no README. Se preferir editar o arquivo à mão:

```bash
# Copie o arquivo de exemplo
cp ~/.commitiarc.example ~/.commitiarc

# Edite conforme necessário
nano ~/.commitiarc
```

### `.commitiaignore` (opcional, por projeto)

Na raiz de um repositório, um `.commitiaignore` controla o que o commitia adiciona sozinho e o que envia à IA. **A semântica é diferente da do `.gitignore`**:

- `+package-lock.json` → o arquivo **é commitado**, mas o diff **não vai para a IA**;
- `.env.local` (sem prefixo) → **não é adicionado automaticamente**; só entra no commit se você já fez `git add` antes.

Veja [COMMITIAIGNORE.md](COMMITIAIGNORE.md) e o modelo [`.commitiaignore.example`](../.commitiaignore.example).

## Atualização

### Automática (ao commitar)

Antes de gerar o commit, o commitia consulta (no máximo 1x por dia, timeout de 3s, silencioso offline) se há versão mais nova. Em terminal interativo ele pergunta `Deseja atualizar agora? [S/n]`; se sim, atualiza e continua o commit com a versão nova. Sem terminal interativo (pipe/CI) ou com `--dry-run`, só informa. Não roda com `--help`, `--version` e `--update`.

| Variável                               | Padrão  | Descrição                                              |
| -------------------------------------- | ------- | ------------------------------------------------------ |
| `COMMITIA_SKIP_UPDATE_CHECK`           | `false` | `true` desliga a checagem de nova versão               |
| `COMMITIA_UPDATE_CHECK_INTERVAL_HOURS` | `24`    | Intervalo mínimo entre consultas à rede (`0` = sempre) |

O cache da consulta fica em `~/.commitia/update-check`.

### Manual

```bash
commitia --update
```

Ou, a partir do clone do repositório:

```bash
cd /path/to/commitia
git pull
./install.sh
```

## Desinstalação

```bash
./uninstall.sh
```

Ou manualmente:

```bash
rm ~/.local/bin/commitia
rm ~/.commitiarc  # opcional
```

## Solução de Problemas

### "command not found: commitia"

Verifique se `~/.local/bin` está no PATH:

```bash
echo $PATH | grep -o '.local/bin'
```

### "amp CLI não encontrado"

Instale o amp CLI ou configure outro provedor:

```bash
# Ou use OpenAI
export OPENAI_API_KEY="sua-chave"
commitia --provider openai
```

### "Não foi possível gerar a mensagem de commit" com uma CLI de IA

Normalmente a CLI não está autenticada. Veja a resposta bruta no log gravado em `.commitia/logs/` e faça login (`cursor-agent login`, `copilot login`, `claude auth login`, `codex login`). Para `gemini-cli`, defina `GEMINI_API_KEY`.

### Erros com lockfiles ou arquivos muito grandes (pnpm-lock, package-lock, yarn.lock...)

O CommitIA já trata esses casos sozinho: commita primeiro os arquivos pequenos e depois cada arquivo grande em commit separado. Se a IA falhar com o diff completo, ele usa um fallback (nome, linhas alteradas e contexto resumido) e, por último, uma mensagem padrão (`chore(deps): atualiza <lockfile>`). Ajuste a detecção no `.commitiarc`:

```bash
COMMITIA_LARGE_FILES="true"          # false desativa o tratamento
COMMITIA_LARGE_FILE_LINES="1000"     # linhas alteradas (0 desativa)
COMMITIA_LARGE_FILE_BYTES="100000"   # bytes do diff/binário (0 desativa)
COMMITIA_LARGE_FILE_PATTERNS="pnpm-lock.yaml yarn.lock *.lock"  # globs; substitui a lista padrão
```

Veja os detalhes na seção "Arquivos grandes" do [README](../README.md).

### "a CLI '...' precisa ser atualizada"

O commitia confere, antes de gerar a mensagem, se a CLI instalada lista no `--help` as flags que ele usa (por exemplo, `--mode` no `cursor-agent`). Se faltar alguma, atualize a CLI:

| Provedor     | Capacidades exigidas (principais)                         | Comando de atualização                                                  |
| ------------ | --------------------------------------------------------- | ----------------------------------------------------------------------- |
| `cursor`     | `--print`, `--output-format`, `--mode`                    | `cursor-agent update`                                                   |
| `copilot`    | `--prompt`, `--silent`, `--deny-tool`, `--no-ask-user`    | `npm install -g @github/copilot@latest` (ou `copilot update`)           |
| `claude`     | `--print`, `--tools`, `--strict-mcp-config`               | `npm install -g @anthropic-ai/claude-code@latest` (ou `claude update`)  |
| `codex`      | `exec` com `--ephemeral`, `--sandbox`, `--output-last-message` | `npm install -g @openai/codex@latest` (ou `codex update`)          |
| `gemini-cli` | `--approval-mode`, `--skip-trust`, `--prompt`             | `npm install -g @google/gemini-cli@latest`                              |

A lista completa de flags por CLI está no [README](../README.md#versões-e-capacidades-exigidas-das-clis). Não há versão mínima fixa: a validação é por capacidade. O mesmo aviso aparece se a CLI responder `unknown option` em tempo de execução.

Em terminal interativo, o commitia oferece rodar esse comando para você (`Deseja atualizar agora? [S/n]`) e, se der certo, continua o commit. Sem terminal interativo ou com `--dry-run`, apenas avisa e aborta.

Para pular a validação preventiva: `export COMMITIA_SKIP_CLI_VERSION_CHECK=true` (ou no `.commitiarc`).

### Permissão negada

```bash
chmod +x ~/.local/bin/commitia
```

## Suporte

Se encontrar problemas, abra uma issue em:
https://github.com/chamizotec/commitia/issues
