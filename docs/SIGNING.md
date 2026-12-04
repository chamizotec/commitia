# Assinatura do instalador (`commitia-setup.exe`)

Algumas empresas (AppLocker, Windows Defender Application Control, SmartScreen em modo restrito) só deixam rodar executáveis **assinados** por um certificado confiável. Hoje o `commitia-setup.exe` **não é assinado**. Este documento descreve a mitigação e o que já está pronto no workflow.

> Importante: assinar o `.exe` não é a única saída. Quem não pode executar `.exe` não-verificado tem alternativas **sem executável**: `install.ps1`, ZIP portátil, Scoop, clone do Git. Veja [INSTALL.md](INSTALL.md#qual-forma-escolher).

## O que o workflow já faz

O passo "Assinar o instalador (opcional...)" de [`.github/workflows/build-installer.yml`](../.github/workflows/build-installer.yml) roda depois de compilar o `.exe` e antes de gerar o `SHA256SUMS`:

- **sem secrets**: não faz nada e o build segue (o `.exe` sai sem assinatura);
- **com os secrets abaixo**: assina com `signtool` (SHA-256, carimbo de tempo da DigiCert), valida com `signtool verify /pa` e só então calcula os hashes publicados.

| Secret                     | Conteúdo                                                  |
| -------------------------- | --------------------------------------------------------- |
| `WINDOWS_CERT_PFX_BASE64`  | O certificado de assinatura de código `.pfx` em Base64    |
| `WINDOWS_CERT_PASSWORD`    | Senha do `.pfx`                                           |

Para gerar o Base64 (PowerShell): `[Convert]::ToBase64String([IO.File]::ReadAllBytes('cert.pfx')) | Set-Clipboard`.

> Desde 2023 as autoridades certificadoras só emitem certificados de assinatura de código com a chave privada em hardware (token/HSM) ou em serviço de nuvem. Por isso um `.pfx` exportável costuma servir apenas para certificados antigos ou emitidos internamente (CA da empresa). Para certificados novos, use uma das opções de nuvem abaixo.

## Como obter uma assinatura

Confira sempre os requisitos atuais de cada serviço antes de contratar.

1. **SignPath Foundation (projetos open source)**: assinatura gratuita para projetos de código aberto elegíveis, integrada ao GitHub Actions (`signpath/github-action-submit-signing-request`). Exige solicitar a aprovação do projeto e que o build seja feito no GitHub. É o caminho mais barato se o repositório for público.
2. **Azure Trusted Signing** (serviço de assinatura da Microsoft, também chamado Artifact Signing): certificados de vida curta gerenciados na nuvem, com a action `azure/trusted-signing-action`. Exige uma conta Azure e a validação de identidade da organização/pessoa. Substitui o passo de `signtool` com `.pfx`.
3. **Certificado comercial OV/EV** (DigiCert, Sectigo, SSL.com...): um certificado **EV** costuma ganhar reputação no SmartScreen imediatamente; o **OV** constrói reputação com o tempo. Pode ser usado via token/HSM ou via serviço de assinatura em nuvem da própria CA (a maioria oferece integração com GitHub Actions).

Qualquer uma delas assina o **`.exe`**. Para o `install.ps1`, a mesma ideia vale com `Set-AuthenticodeSignature` (necessário apenas se a política de execução da empresa for `AllSigned`).

## Outras mitigações para a TI da empresa

- Cada release publica o `SHA256SUMS` (hash do `.exe`, do ZIP portátil): a TI pode **liberar por hash** (allowlist) ou validar a origem antes de distribuir.
- O ZIP portátil e o `install.ps1` são texto e não executam binários baixados; podem ser revisados e hospedados em um repositório interno (veja "Mirror interno" em [INSTALL.md](INSTALL.md)).
- O código-fonte do instalador está em [`installer/commitia.iss`](../installer/commitia.iss) e pode ser compilado internamente, assinando com o certificado da própria empresa.
