# Manifest winget do CommitIA (modelo)

Esta pasta traz um **modelo** de manifest do [Windows Package Manager](https://learn.microsoft.com/windows/package-manager/) em três arquivos (versão, instalador e locale `pt-BR`, schema 1.6.0). **Nada foi publicado** e o hash está zerado (`InstallerSha256`): preencha antes de usar.

Identificador: `chamizotec.CommitIA`.

## Por que usa o instalador `.exe`?

O winget só expõe como comando um executável nativo ("portable" = `.exe`); ele não consegue publicar o `commitia.cmd` do ZIP portátil como comando. Por isso o manifest aponta para o `commitia-setup.exe` (Inno Setup, `InstallerType: inno`, `Scope: user`, sem administrador) e declara `Git.Git` como dependência. Se a sua empresa bloqueia `.exe`, prefira `install.ps1`, o ZIP portátil ou o Scoop (veja [docs/INSTALL.md](../../docs/INSTALL.md)).

`ProductCode` vem do `AppId` do `installer/commitia.iss` (`{9E93A9D8-FE86-4BC7-A534-64666B6A4A34}`) mais o sufixo `_is1` do Inno Setup.

## Como publicar uma versão

1. Crie a release `vX.Y.Z` (o workflow anexa `commitia-setup.exe`, o ZIP portátil e o `SHA256SUMS`).
2. Troque a versão e o hash nos três arquivos (o hash do `.exe` é a linha `commitia-setup.exe` do `SHA256SUMS`, em maiúsculas):

   ```powershell
   (Get-FileHash .\commitia-setup.exe -Algorithm SHA256).Hash
   ```

3. Valide e teste localmente:

   ```powershell
   winget validate --manifest packaging\winget
   winget settings --enable LocalManifestFiles        # uma vez, como administrador
   winget install --manifest packaging\winget
   ```

4. Publicação:
   - **Primeira vez**: abra um PR em [microsoft/winget-pkgs](https://github.com/microsoft/winget-pkgs) com os arquivos em `manifests/c/chamizotec/CommitIA/<versão>/` (ou use `wingetcreate new <url do .exe>`).
   - **Versões seguintes**: `wingetcreate update chamizotec.CommitIA --version X.Y.Z --urls https://github.com/chamizotec/commitia/releases/download/vX.Y.Z/commitia-setup.exe --submit`.

O pipeline do `winget-pkgs` valida o instalador (antivírus/SmartScreen) e pode recusar executáveis sem assinatura ou sem reputação; assinar o `.exe` ajuda (veja [docs/SIGNING.md](../../docs/SIGNING.md)).

## Repositório interno / mirror próprio

Empresas que mantêm uma fonte winget privada (`winget source add`) podem hospedar estes mesmos manifests. A instalação por `winget install --manifest` também funciona a partir de uma pasta local com `LocalManifestFiles` habilitado.
