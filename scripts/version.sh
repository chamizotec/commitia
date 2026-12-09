#!/usr/bin/env bash
#
# Atualiza VERSION em bin/commitia, cria a tag vX.Y.Z e envia o commit e a tag.
#
# A mensagem do commit é "chore: bump version to X.Y.Z" de propósito: o workflow
# bump-version.yml ignora esse padrão e não incrementa o patch de novo.
# A tag vX.Y.Z dispara o build do instalador, que exige tag == VERSION.
#
# Uso:
#   ./scripts/version.sh                     # incrementa o patch
#   ./scripts/version.sh minor               # 1.0.21 -> 1.1.0
#   ./scripts/version.sh major               # 1.0.21 -> 2.0.0
#   ./scripts/version.sh 1.2.0               # versão explícita
#   ./scripts/version.sh --dry-run           # só mostra o que faria
#   ./scripts/version.sh -y                  # sem confirmação
#
# A base do incremento é a maior entre a VERSION do arquivo e as tags vX.Y.Z
# já existentes (local e origin), para não recriar uma tag.
#

set -euo pipefail

ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || {
  echo "Não está em um repositório Git." >&2
  exit 1
}
cd "$ROOT"

FILE="bin/commitia"
REMOTE="origin"
BRANCH="main"

DRY_RUN=false
ASSUME_YES=false
PART="patch"

usage() {
  sed -n '3,18p' "$0" | sed 's/^# \{0,1\}//'
}

die() {
  echo "✗ $1" >&2
  exit 1
}

is_semver() {
  [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
}

# 0 se $1 > $2
version_gt() {
  local IFS=.
  local -a a b
  local i x y
  read -r -a a <<< "$1"
  read -r -a b <<< "$2"
  for i in 0 1 2; do
    x=${a[$i]:-0}
    y=${b[$i]:-0}
    if (( x > y )); then return 0; fi
    if (( x < y )); then return 1; fi
  done
  return 1
}

bump_version() {
  local version="$1" part="$2"
  local major minor patch
  major=${version%%.*}
  minor=${version#*.}
  minor=${minor%%.*}
  patch=${version##*.}
  case "$part" in
    major) echo "$((major + 1)).0.0" ;;
    minor) echo "${major}.$((minor + 1)).0" ;;
    patch) echo "${major}.${minor}.$((patch + 1))" ;;
    *) die "Parte de versão desconhecida: $part" ;;
  esac
}

file_version() {
  local version
  [ -f "$FILE" ] || die "Arquivo não encontrado: $FILE"
  version=$(grep -m1 '^VERSION="' "$FILE" | sed 's/^VERSION="\(.*\)"/\1/' || true)
  is_semver "$version" || die "VERSION inválida em $FILE: '${version:-vazia}'"
  echo "$version"
}

# Maior tag vX.Y.Z local. Vazio se não houver.
highest_tag_version() {
  local tag version highest=""
  while IFS= read -r tag; do
    [ -n "$tag" ] || continue
    version=${tag#v}
    is_semver "$version" || continue
    if [ -z "$highest" ] || version_gt "$version" "$highest"; then
      highest=$version
    fi
  done < <(git tag -l 'v[0-9]*')
  echo "$highest"
}

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    -y|--yes) ASSUME_YES=true ;;
    -n|--dry-run) DRY_RUN=true ;;
    patch|minor|major) PART="$1" ;;
    -*) die "Opção desconhecida: $1 (use --help)" ;;
    *)
      is_semver "$1" || die "Versão inválida: '$1'. Use X.Y.Z, patch, minor ou major."
      PART="$1"
      ;;
  esac
  shift
done

CURRENT_BRANCH=$(git branch --show-current 2>/dev/null || true)
[ -n "$CURRENT_BRANCH" ] || die "HEAD destacado. Faça checkout em $BRANCH."
[ "$CURRENT_BRANCH" = "$BRANCH" ] || die "Você está em '$CURRENT_BRANCH'. O release sai da branch $BRANCH."

if [ -n "$(git status --porcelain)" ]; then
  die "A árvore de trabalho não está limpa. Commit ou descarte as alterações antes de versionar."
fi

git remote get-url "$REMOTE" >/dev/null 2>&1 || die "Remote '$REMOTE' não existe."

echo "→ Buscando tags e $BRANCH em $REMOTE..."
git fetch "$REMOTE" --tags --quiet

counts=$(git rev-list --left-right --count "HEAD...${REMOTE}/${BRANCH}")
ahead=${counts%%[[:space:]]*}
behind=${counts##*[[:space:]]}
if [ "$behind" != "0" ]; then
  die "A branch $BRANCH está $behind commit(s) atrás de ${REMOTE}/${BRANCH}. Faça pull antes."
fi

CURRENT=$(file_version)
HIGHEST_TAG=$(highest_tag_version)
BASE=$CURRENT
if [ -n "$HIGHEST_TAG" ] && version_gt "$HIGHEST_TAG" "$CURRENT"; then
  BASE=$HIGHEST_TAG
fi

if is_semver "$PART"; then
  NEW=$PART
  version_gt "$NEW" "$CURRENT" || die "A versão $NEW não é maior que a VERSION atual ($CURRENT)."
  if [ -n "$HIGHEST_TAG" ] && ! version_gt "$NEW" "$HIGHEST_TAG"; then
    die "A tag v$HIGHEST_TAG já existe e é maior ou igual a $NEW."
  fi
else
  NEW=$(bump_version "$BASE" "$PART")
fi

TAG="v$NEW"
if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
  die "A tag $TAG já existe localmente."
fi
if git ls-remote --exit-code --tags "$REMOTE" "refs/tags/$TAG" >/dev/null 2>&1; then
  die "A tag $TAG já existe em $REMOTE."
fi

echo ""
echo "Versão no arquivo:  $CURRENT"
if [ -n "$HIGHEST_TAG" ]; then
  echo "Maior tag:          v$HIGHEST_TAG"
else
  echo "Maior tag:          nenhuma"
fi
if [ "$BASE" != "$CURRENT" ]; then
  echo "Base do incremento: $BASE (a tag está à frente do arquivo)"
fi
echo "Nova versão:        $NEW"
echo "Tag:                $TAG"
echo "Commit:             chore: bump version to $NEW"
if [ "$ahead" != "0" ]; then
  echo "Push:               $REMOTE $BRANCH ($ahead commit(s) local(is) ainda não enviado(s)) e $TAG"
else
  echo "Push:               $REMOTE $BRANCH e $TAG"
fi
echo ""

if [ "$DRY_RUN" = true ]; then
  echo "Dry-run: nenhum arquivo, commit, tag ou push foi feito."
  exit 0
fi

if [ "$ASSUME_YES" != true ]; then
  [ -t 0 ] || die "Sem terminal para confirmar. Rode de novo com --yes."
  read -r -p "Continuar? [s/N] " answer
  case "$answer" in
    s|S|sim|Sim) ;;
    *) echo "Cancelado."; exit 1 ;;
  esac
fi

perl -i -pe 'if (!$done && /^VERSION="/) { s/^VERSION="[^"]*"/VERSION="'"$NEW"'"/; $done = 1 }' "$FILE"
UPDATED=$(file_version)
[ "$UPDATED" = "$NEW" ] || die "Não foi possível gravar VERSION=$NEW em $FILE (ficou $UPDATED)."

if ! git add -- "$FILE"; then
  git restore --staged -- "$FILE" 2>/dev/null || true
  git restore -- "$FILE"
  die "git add falhou; alteração desfeita."
fi

if ! git commit -m "chore: bump version to $NEW"; then
  git restore --staged -- "$FILE" 2>/dev/null || true
  git restore -- "$FILE"
  die "O commit falhou; alteração desfeita."
fi
echo "✓ Commit: chore: bump version to $NEW"

if ! git tag -a "$TAG" -m "$TAG"; then
  die "O commit foi criado, mas a tag $TAG falhou. Nada foi enviado."
fi
echo "✓ Tag: $TAG"

if ! git push "$REMOTE" "$BRANCH" "$TAG"; then
  die "Commit e tag foram criados localmente, mas o push falhou. Envie com: git push $REMOTE $BRANCH $TAG"
fi

echo ""
echo "✓ $TAG publicada em $REMOTE ($BRANCH)."
