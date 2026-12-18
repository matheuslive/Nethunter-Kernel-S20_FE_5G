#!/bin/bash
# Inicia ./build.sh assim que houver RAM para o piso de -j (jobs_by_mem pede
# 6 GB para o minimo -j4). Enquanto estiver barrado por RAM, tenta liberar
# daemons Gradle OCIOSOS antes de so esperar -- regra do usuario (2026-12-18,
# ver memoria build-retoma-em-6gb / flash-instala-companion-junto).
#
# Seguranca: so para daemons que sao comprovadamente OCIOSOS (0 jiffies de CPU
# numa amostra de 3 s) e SO processos GradleDaemon (nunca outro java: Android
# Studio, Kotlin daemon avulso etc.). Um daemon OCUPADO (build em andamento,
# que pode ser de outra sessao -- os builds sao serializados pelo gradle-serial)
# fica intocado. Usa SIGTERM (shutdown limpo do daemon), nunca SIGKILL, para
# nao abortar um build que tenha comecado na janela de corrida. Parar um daemon
# ocioso so custa o proximo build do usuario subir um daemon novo.
#
# Uso: tools/build-when-ram.sh [args repassados ao build.sh]
#   NEED_GB=6        piso de RAM (default 6 = -j4 do jobs_by_mem)
#   MAX_WAIT=2400    teto de espera em s (default 40 min)
#   NO_GRADLE_STOP=1 so espera, nao para daemon Gradle nenhum
set -uo pipefail
DIR=$(cd "$(dirname "$0")/.." && pwd); cd "$DIR" || exit 1
NEED_GB=${NEED_GB:-6}; MAX_WAIT=${MAX_WAIT:-2400}; STEP=20

memgb() { awk '/^MemAvailable:/{print int($2/1048576)}' /proc/meminfo; }

# jiffies de CPU (utime+stime) do PID, robusto a comm com espacos/parenteses.
cpu_jiffies() { awk '{sub(/^[0-9]+ \([^)]*\) /,""); print $12+$13}' "/proc/$1/stat" 2>/dev/null; }

# imprime os PIDs de daemons Gradle OCIOSOS (sem gasto de CPU em 3 s).
idle_gradle_pids() {
	local pids p t1 t2
	pids=$(pgrep -f 'org\.gradle\.launcher\.daemon' 2>/dev/null) || true
	[ -z "$pids" ] && return 0
	local -A j0=()
	for p in $pids; do j0[$p]=$(cpu_jiffies "$p"); done
	sleep 3
	for p in $pids; do
		t1=${j0[$p]:-}; t2=$(cpu_jiffies "$p")
		[ -n "$t1" ] && [ -n "$t2" ] || continue   # morreu no meio da amostra
		[ "$t1" = "$t2" ] && echo "$p"              # 0 jiffies em 3 s = ocioso
	done
}

try_free_gradle() {
	[ "${NO_GRADLE_STOP:-}" = 1 ] && return 0
	local idle
	idle=$(idle_gradle_pids)
	[ -z "$idle" ] && { echo ">> sem daemon Gradle ocioso para liberar"; return 0; }
	echo ">> parando (SIGTERM) daemons Gradle ociosos:" $idle
	# shellcheck disable=SC2086
	kill -TERM $idle 2>/dev/null || true
	sleep 5
}

waited=0
[ "$(memgb)" -lt "$NEED_GB" ] && try_free_gradle
while [ "$(memgb)" -lt "$NEED_GB" ]; do
	if [ "$waited" -ge "$MAX_WAIT" ]; then
		echo "!! timeout ${MAX_WAIT}s: MemAvailable $(memgb) GB < ${NEED_GB} GB. Libere memoria e rode de novo."
		exit 2
	fi
	sleep "$STEP"; waited=$((waited + STEP))
	# a cada ~2 min tenta de novo: um build de outra sessao pode ter terminado
	# e deixado o daemon ocioso.
	[ $((waited % 120)) -eq 0 ] && try_free_gradle
done

echo ">> MemAvailable $(memgb) GB (apos ${waited}s), iniciando build"
exec ./build.sh "$@"
