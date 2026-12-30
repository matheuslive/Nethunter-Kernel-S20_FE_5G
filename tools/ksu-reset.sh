#!/bin/sh
# ksu-reset.sh [<arvore do kernel>]
#
# Volta o submodulo KernelSU-Next/ ao commit dele se o working tree nao for
# exatamente "commit + patches/kernelsu-next/*.patch" desta arvore: sobra de
# patch de outra versao (ex.: o 0003 da v4.15 ao reproduzir a v4.13), que o
# ksu-patches.sh nao reverte. Ja igual: nao toca em nada (mtimes intactos).
# O que for descartado fica antes em build/r8q/ksu-reset-<data>.patch.
# Arquivo nao rastreado no submodulo nao e apagado, so avisado.
# Chamado pelo repro-release.sh antes do ksu-patches.sh.
set -eu
K=$(readlink -f "${1:-$(dirname "$0")/..}")
S=$K/KernelSU-Next
grep -q 'path = KernelSU-Next' "$K/.gitmodules" 2>/dev/null || exit 0
# submodulo vazio: o git -C cairia no repo do kernel, e o checkout seria nele
[ "$(git -C "$S" rev-parse --show-toplevel 2>/dev/null)" = "$S" ] ||
	{ echo "!! $S vazio: git submodule update --init KernelSU-Next" >&2; exit 1; }

NEW=$(git -C "$S" ls-files --others --exclude-standard)
[ -z "$NEW" ] || printf '>> aviso: nao rastreado em KernelSU-Next: %s\n' $NEW >&2

# Estado esperado (commit + patches) num index temporario
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export GIT_INDEX_FILE="$T/index"
git -C "$S" read-tree HEAD
for p in "$K"/patches/kernelsu-next/*.patch; do
	[ -e "$p" ] || continue
	git -C "$S" apply --cached "$p" ||
		{ echo "!! KernelSU-Next: ${p##*/} nao aplica no commit do submodulo" >&2; exit 1; }
done
git -C "$S" update-index -q --refresh >/dev/null || true
if git -C "$S" diff --quiet; then
	echo ">> KernelSU-Next: so os patches desta arvore, nada a reverter"
	exit 0
fi
unset GIT_INDEX_FILE

# Limpo no commit: os patches que faltam sao com o ksu-patches.sh
git -C "$S" diff --quiet HEAD && exit 0
mkdir -p "$K/build/r8q"
B=$K/build/r8q/ksu-reset-$(date +%Y%m%d-%H%M%S).patch
git -C "$S" diff --binary HEAD > "$B"
git -C "$S" checkout -q HEAD -- .
echo ">> KernelSU-Next: working tree zerado (diff anterior em $B)"
