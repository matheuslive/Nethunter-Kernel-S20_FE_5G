# shellcheck shell=bash
# Resumo de metricas do build + ccache. Carregado (source) pelo build.sh e
# pelo tools/repro-release.sh; nao executar.
#
# metrics_start <rotulo> <objdir> <historico.tsv> [ccache=1|0]
#   marca o inicio e liga o stats log do ccache SO deste build
#   (CCACHE_STATSLOG=<objdir>/ccache-stats.log, truncado aqui): os contadores
#   globais do `ccache -s` misturam todos os projetos e nao sao zerados.
#   Instala um trap EXIT: o resumo sai tambem quando o build falha.
#
# O resumo vai para a tela, para <objdir>/build-metrics.txt e ganha uma linha
# no <historico.tsv>. "uncacheable" alto e normal no kbuild (cc -E, probes de
# cc-option/as-instr); o que importa e hit/miss das compilacoes.
#
# Hit baixo num build sem mudanca de fonte: objdir em outra profundidade
# (as chaves guardam o caminho relativo ../include; out/ e .wt/<x>/out tem a
# mesma), toolchain trocado (CCACHE_COMPILERCHECK) ou .config diferente
# (autoconf.h entra em todo objeto).

metrics_start() {
	M_LABEL=$1 M_OUT=$2 M_HIST=$3 M_CCACHE=${4:-1}
	M_T0=$(date +%s)
	M_MEM=$(awk '/^MemAvailable:/ { printf "%.1f", $2 / 1048576 }' /proc/meminfo)
	mkdir -p "$M_OUT"
	if [ "$M_CCACHE" = 1 ]; then
		export CCACHE_STATSLOG=$M_OUT/ccache-stats.log
		: > "$CCACHE_STATSLOG"
	fi
	trap 'metrics_summary $?' EXIT
}

metrics_summary() {
	local rc=$1 secs st hit dh ph miss unc pct cache max dirs
	trap - EXIT
	secs=$(( $(date +%s) - M_T0 ))
	[ "$rc" = 0 ] && st=ok || st="FALHOU (exit $rc)"
	{
		echo
		echo "== metricas: $M_LABEL -- $st =="
		printf '%-10s: %dm%02ds  (-j%s, MemAvailable %s GB no inicio)\n' \
			tempo $((secs / 60)) $((secs % 60)) "${JOBS:-?}" "$M_MEM"
		if [ "$M_CCACHE" != 1 ] || [ ! -s "${CCACHE_STATSLOG:-}" ]; then
			echo "ccache    : desligado (CONFIG_DEBUG_INFO=y ou sem ccache)"
			hit=- miss=- pct=-
		else
			{
				read -r dh ph miss unc
				# shellcheck disable=SC2016
				dirs=$(sort -k2 -nr | head -4 | awk '{ printf "%s%s %d", (NR > 1 ? ", " : ""), $1, $2 }')
			} < <(awk '
				/^# / { f = substr($0, 3); next }
				$1 == "direct_cache_hit" { d++ }
				$1 == "preprocessed_cache_hit" { p++ }
				$1 == "cache_miss" { m++; sub(/^(\.\.\/)+/, "", f); split(f, a, "/"); dir[a[1]]++ }
				/^(called_for|compile_failed|compiler_produced|no_input|preprocessor_error|unsupported)/ { u++ }
				END {
					printf "%d %d %d %d\n", d, p, m, u
					for (k in dir) print k, dir[k]
				}' "$CCACHE_STATSLOG")
			hit=$((dh + ph))
			if [ $((hit + miss)) -gt 0 ]; then
				pct=$(awk -v h="$hit" -v m="$miss" 'BEGIN { printf "%.1f", 100 * h / (h + m) }')
			else
				pct=0
			fi
			printf '%-10s: %s%% de hit: %d hits (%d direct, %d preproc), %d misses\n' \
				ccache "$pct" "$hit" "$dh" "$ph" "$miss"
			printf '%-10s  uncacheable %d (cc -E e probes do kbuild: normal)\n' "" "$unc"
			[ -z "$dirs" ] || printf '%-10s: %s\n' "miss/dir" "$dirs"
			cache=$(ccache --print-stats 2>/dev/null |
				awk '$1 == "cache_size_kibibyte" { printf "%.1f", $2 / 1048576 }')
			max=$(ccache -k max_size 2>/dev/null)
			printf '%-10s: %s GB de %s GB (%s)\n' cache "${cache:-?}" "${max%G}" \
				"$(ccache -k cache_dir 2>/dev/null)"
			if [ "$miss" -gt 500 ] && awk -v p="$pct" 'BEGIN { exit !(p < 50) }'; then
				echo "!! hit baixo: fonte/.config mudou? se nao, ver tools/build-metrics.sh"
			fi
		fi
	} > "$M_OUT/build-metrics.txt"
	cat "$M_OUT/build-metrics.txt"
	if [ -n "$M_HIST" ]; then
		mkdir -p "$(dirname "$M_HIST")"
		[ -s "$M_HIST" ] ||
			printf 'data\trotulo\texit\tsegundos\tjobs\thits\tmisses\thit_pct\n' > "$M_HIST"
		printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date '+%F %T')" "$M_LABEL" \
			"$rc" "$secs" "${JOBS:-?}" "$hit" "$miss" "$pct" >> "$M_HIST"
	fi
	return "$rc"
}
