# TODO

## Consumo / standby / desempenho

### `#1` Medir o kernel atual (v4.28) contra as baselines v4.4/v4.6
*média* — (2026-08-11, consolidado 2026-08-13) — a medição da v4.7 nunca foi feita e o aparelho já roda a v4.28 (revisto em 2026-12-27): o resultado passa a ser o acumulado de tudo desde a v4.6, não o efeito isolado da segunda onda. Falta **acumular 24-48 h de uso** e repetir a captura para comparar com `docs/baseline/v4.4-*` (sem otimizacao) e `v4.6-*` (primeira onda, capturada com ~15 h antes de gerar a v4.7). Criterios: (a) razao **system/user** do `Total cpu time` do batterystats, para carga parecida — o numero mais direto do efeito dos debugs de hot path; na v4.4 o UID 0 fechou `u=18m13s` contra `s=1h10m17s` em 3 h 22 min; (b) residencia de frequencia por `time_in_state` (existe desde a v4.6); (c) `compact_stall`/`compact_fail` e `pgmajfault` do `/proc/vmstat`, agora que o THP parou de tentar alocar a esmo (`thp_fault_fallback` saiu de 231.983 para 0). ⚠️ Cuidados do README da baseline: contadores do kernel zeram no boot e batterystats zera na carga (janelas diferentes, nao misturar), e a baseline da v4.4 foi tirada com a tela ligada **89,2% do tempo**, entao so vale comparar contra uso semelhante

### `#2` Decidir o que fazer com o piso do little (culpado ja identificado)
*baixa* — (2026-08-11) — e o `/vendor/bin/init.qcom.post_boot.sh`, bloco `"kona")`, linha 5233: `echo 691200 > .../policy0/scaling_min_freq`. **Nao e restricao de hardware** — escrever `300000` funciona, persiste (o script roda uma vez, no boot) e o little passa a usar 300/403/518/614 MHz na hora; medido ~4,5% de residencia nas 4 freqs baixas em ~20 min de uso leve. Trade-off: o 691200 e provavelmente deliberado da Qualcomm por latencia/jank na UI, entao remover troca energia por responsividade — nao e ganho gratis, precisa de teste de uso real. **Persistir exige `service.sh` do modulo Magisk** (roda depois do post_boot); mudar no kernel/defconfig nao adianta. **Decisao de 2026-08-11: nao mexer por ora** — o teste foi revertido e o aparelho esta no valor de fabrica (691200). Se um dia valer testar, o caminho e o `service.sh`, e o criterio de aceite tem que incluir jank/responsividade, nao so residencia de frequencia

## Bateria / carga (kernel)

### `#3` (opcional) Expor em sysfs os limites de swelling e de fim/recomeço de carga
*baixa* — Nada disso tem sysfs, e o DTB não chega ao device: só override no `sec_battery_dt.c`, com a receita do `batt_age_step` (v4.5). Dos quatro grupos originais, `siop_*` e `dc_step_chg_*` estão feitos e validados (2026-11-01, ver DONE). Faltam dois, na ordem 2 → 1:

1. **Swelling completo** (~24 props: `swelling_high_temp_block/recov/current/topoff`, `low_temp_1st/2nd/3rd`, `drop_float_voltage`). É a proteção contra estufamento: acima/abaixo de certas temperaturas da bateria o driver corta ou reduz a corrente, baixa a float (`drop_float_voltage`) e só volta ao normal depois da histerese (`recov`). Expor permite mexer nos limites térmicos e na float de calor/frio. É o grupo de maior risco: ele existe para proteger a célula.
2. **Fim e recomeço de carga** (`full_condition_*`, `recharge_condition_vcell/soc`). Definem quando a carga é dada por completa (tensão, SOC e corrente de corte) e quanto a bateria tem que cair para voltar a carregar. Hoje vêm do pacote do age forecast (`AGE_STEP=2` aplica `full_condition_vcell`/`recharge_vcell` do degrau). Expor deixa ajustar a janela de recarga (ex.: recarregar só abaixo de X %), independente do degrau.

## Base do kernel / toolchain

### `#4` Base do kernel — decisão parcial (2026-08-07):
*baixa* — fica no Nethunter 4.19.113 por ora (boota, em uso). Porte de stable 113→325 para esta árvore **descartado** (medido, ver DONE). A rota de atualização, se um dia valer, é consertar o boot do `~/Android/not_samsung.sm8250-4.19` (4.19.325 + KSU), que já tem o source ACK e o mesmo suporte a dongle — o usuário já testou e **não boota no S20**. Diagnóstico barato disponível: `/proc/last_kmsg` (ramoops sec_debug, 2 MB, sobrevive ao reboot) aponta o culpado do boot falho. Custo: horas; se falhar não se perde nada (adicionado 2026-08-06, atualizado 2026-08-07)

### `#5` repro-release.sh: reverter os patches do KernelSU-Next antes de reproduzir versão antiga
*baixa* — (2026-11-03) — o `tools/ksu-patches.sh` só aplica os `patches/kernelsu-next/*.patch` presentes no KDIR e pula os já aplicados; não reverte patch que saiu da lista. Reproduzir a v4.13/v4.14 num checkout cujo submódulo já tem o 0003 (v4.15) aplicado leva o 0003 junto e o build não é o da release. Contorno: `git -C KernelSU-Next checkout -- .` antes do repro; fix: o `repro-release.sh` (ou o `ksu-patches.sh`) zerar o working tree do submódulo antes de aplicar

### `#6` ThinLTO: testado e DESCARTADO — so retomar com benchmark no aparelho
*baixa* — (2026-08-12) — builda (exit 0), mas o `text` fica **+0,2%**, ou seja, o LTO praticamente nao mexeu no codigo; residente +0,7% e `Image.gz-dtb` +4,4%. E custa **quatro mudancas acopladas**: linker do kernel inteiro trocado para `ld.lld`, `MODVERSIONS` desligado (mudanca de ABI), `-j3` obrigatorio (a RAM da workstation e disputada com as VMs do PVE) e build muito mais lento. O ganho de "3-5%" **nunca foi verificado** aqui, e tamanho nao mede velocidade — se um dia for retomado, o criterio de aceite tem que ser **benchmark no aparelho**. Mapa completo dos obstaculos (incluindo o bug de `genksyms` com `union __packed` que existe na arvore desde sempre e vira erro fatal sob LTO) na memoria do projeto. Build descartado e arvore limpa; o `wirus_defconfig` nunca foi tocado

## Otimizações dos kernels de terceiros (inventário, 2026-11-03)

Levantado na tarefa do KernelSU (v4.13), só o zram lz4/zstd foi implementado (v4.17). Fontes: release notes dos
kernels do r8q (ZenoKernel v2.0, Shadow, Wraith, QueenX; canal `t.me/r8q_dev`) e os commits do
`notkernel-oss/not_samsung.sm8250-4.19` (`lineage-23.2..IT`, base de todos eles). Regras
para qualquer item: medir contra as baselines de `docs/baseline/` (TODO `#1`; contadores
zeram no boot e o batterystats na carga), e lembrar que o `init.qcom.post_boot.sh` reimpõe os
tunables de cpufreq no boot (memória do projeto): default de kernel só vale se o script não
mexe no mesmo atributo, senão o caminho é o `service.sh` de um módulo. O ThinLTO já foi
testado e descartado (`#6`). Mudança que altere layout de struct muda CRCs: companion e
nomount.ko se recompilam juntos.

### `#7` Teto/undervolt de GPU (Zeno 910 MHz @ 390 mV, Shadow-OC/Wraith 840, QueenX 411–900, battkeeper 305–587)
*baixa* — Origem: not `394e921ae6ab` (kona-v2-gpu.dtsi "Import not_kernel changes"), `58f38ac1e829` (`min_pwrlevel` fixo em 7), repos `Z3phery/queenX` e do Zeno (fenixistark). **Obstáculo:** a tabela é do DT, e o DT não chega ao aparelho pelo AnyKernel (o boot v2 usa a seção `dtb` stock; memória `dtb-nao-vai-pelo-anykernel`). Exigiria gravar a seção dtb do boot ou reescrever a tabela no driver kgsl em C. **Atalho sem kernel:** o lado bateria (teto à la battkeeper) sai em runtime por `/sys/class/kgsl/kgsl-3d0/max_pwrlevel`/`max_gpuclk` num `service.sh`, e dá para testar já. Risco: OC = calor e instabilidade (o Zeno recomenda cooler); UV = travamento da GPU sob carga. Medir: `gpu_clock_stats`/`gpubusy` do kgsl, temperatura (`thermal_zone*`), batterystats com carga de jogo/vídeo igual, e travamentos no `last_kmsg`

### `#8` Schedutil "Sultan" / DVFS headroom / boost de CPU (Zeno; not)
*baixa* — Origem: not `e482ce10af8a`, `1a447a610145`, `018a1eaef430`, `a1a934a58f02`, `44441270554f` (headroom capacity-aware, sem o 1,25 mágico, tunable de response time) e, no Zeno, o "HAL bypass via verify_within_limits" (Silver 300 MHz, Gold 1,8 GHz, Prime 2,42 GHz por 200 ms). **Atrito:** esta árvore usa WALT (`CONFIG_SCHED_WALT=y`) e o schedutil da Qualcomm, e o not trocou o WALT por PELT/CASS/uclamp (~400 commits), então os patches não entram isolados. O que é tunable o post_boot reimpõe. Risco: médio/alto (núcleo do scheduler; jank ou bateria). Medir: `time_in_state` por cluster, razão system/user do batterystats, `dumpsys gfxinfo` (para arquivo) em rolagem fixa

### `#9` TCP BBR e fq/fq_codel
*baixa* — Origem: Zeno ("Native BBR kthread"), not `93422676e7e4` (fq_codel como qdisc padrão; o not usa westwood). Aqui: `DEFAULT_TCP_CONG="cubic"` e `# CONFIG_TCP_CONG_BBR is not set` e `# CONFIG_NET_SCH_FQ is not set` (conferido na v4.28). Ligar `TCP_CONG_BBR` + `NET_SCH_FQ` (o BBR do 4.19 precisa do pacing do fq) é config pura e o default se escolhe por sysctl (`net.ipv4.tcp_congestion_control`) sem mudar o kernel de novo. Risco: baixo. Medir: `iperf3` (Wi-Fi e LTE) para um host da LAN e da internet, e latência sob carga (bufferbloat: ping durante o upload)

### `#10` kgsl: prioridade do worker, eventos em kthread, timeouts (Wraith; not)
*baixa* — Origem: not `36708536f426` (worker prio), `8214b9e599b4` (kthread para eventos), `8f72e7bd0d12` (mais ringbuffer inflight), `c7826a3eb77c`, `84df505c9c99` (snapshot desligado); Wraith "kgsl timeout changes/adjustments" (commits no repo do Z3phery). Risco: médio (GPU hang/recovery). Medir: `gfxinfo` (janky frames) e `kgsl` fault/recovery no dmesg

### `#11` Boost de CPU/DDR no toque e no top-app (not; Wraith "ddr boost")
*baixa* — Origem: not `2823aed97ecd` (boost de cpu/ddr de 500 ms), `b9964bbd0439` (boost quando processo do zygote vira top-app), `96e7057f7681` (input booster da Samsung modificado), `CONFIG_DEVFREQ_BOOST`. Este kernel já tem o input booster stock da Samsung. Risco: gasto de bateria; ganho só de responsividade. Medir: latência de abrir app (`am start -W`, display virtual) e batterystats

### `#12` Escalonador de I/O SSG da Samsung
*baixa* — Origem: not `bae231bfcd55` (SSG do G998U), `e912bcaa2ffe`/`6de3fc59a09d` (updates do S22/S23), `68ea61255242` (max available ratio 25), `a617fa15f07b` (só SSG). Aqui: deadline/kyber, sem SSG. Risco: baixo/médio (é código da própria Samsung, mas de outro SoC/firmware). Medir: AndroBench (seq/random), tempo de abertura de app frio, `iostat`/`/proc/diskstats`

### `#13` UFS a 403 MHz e HZ 100/300 (QueenX; not)
*baixa* — QueenX: UFS OC para 403 MHz e timer de 100 Hz; not: `CONFIG_HZ=300`. Aqui HZ=250. **UFS OC: não recomendo** (risco de corrupção do armazenamento, e a tabela de clock também é do DT, bloqueada como no `#7`). HZ é config pura, mas muda tudo o que é baseado em jiffies (e os `.ko` do companion se recompilam juntos). Ganho de bateria do HZ menor não medido em lugar nenhum. Medir: wakeups/s e residência de idle (`cpuidle`), batterystats em standby, jank

### `#14` `WQ_POWER_EFFICIENT_DEFAULT` e RCU lazy
*baixa* — Origem: not (`CONFIG_WQ_POWER_EFFICIENT_DEFAULT=y`, `CONFIG_RCU_LAZY=y` com ~610 commits de RCU backportados). O WQ é config pura e de risco baixo (workqueues unbound migram para CPU acordada). O RCU_LAZY **não é portável** sem o pacote de backports inteiro. Medir: wakeups no standby (baseline v4.4/v4.6) e batterystats de tela apagada

## Validação

### `#15` Conferir com 24 h de uptime se a detecção de atividade do Google ainda acorda o aparelho
*validação* — na v4.7 (2026-08-13) o `*walarm*:com.google.android.location.ALARM_WAKEUP_ACTIVITY_DETECTION` dava 719 dos 1217 wakeups do GMS em 35 h. Em 2026-12-27, na v4.28 com 34 min de uptime, ele não aparece no `dumpsys alarm` (no ritmo antigo seriam ~11) e o GMS tem 29 wakeups por outros alarmes. Amostra curta: repetir com ≥ 24 h de uptime (agendado no etweb para 2026-12-28 04:10). Sumiu → fechar como resolvido; voltou → decidir de novo. Revogar "Atividade física" do Google Play Services não deve ser possível pelas Configurações: a permissão está `SYSTEM_FIXED`

### `#16` Validar a quarta onda de kmsg (v4.18, segue na v4.28) carregando e com a câmera
*validação* — Com o aparelho descarregando e sem abrir a câmera, as fontes da quarta onda deram 0 linha/min ([finding](docs/findings/2026-11-16-kmsg-v4.18.md)). Falta capturar (1) **carregando por USB-PD**, `battery/status` = `Charging`, contra 1378/min na v4.17, com projeção de ~470/min; e (2) com a **câmera aberta e fechada algumas vezes**. Medir com `~/Android/S20FE_re/scripts/kmsg-top.py` e `tools/kmsg-onda4-proj.py`. (adicionado 2026-11-16; os candidatos da quinta onda saíram na v4.19)

### `#17` Confirmar o keepalive do PPS manual (firmware MAX77705 vs. kernel)
*validação* — (2026-12-27) — a v4.27 (PPS manual) reenvia o request PPS a cada 10 s (`sec_direct_chg_pps_manual_work`); falta provar se isso é necessário ou se o firmware do MAX77705 segura o PPS sozinho (memória `pps-keepalive-pca9468-so-le-adc`; na validação de 2026-12-27 o PPS segurou 9 V por >1 min, mas com o keepalive **ligado**, então não isola a causa). Não há sysfs/param para desligar o keepalive → exige **kernel de teste**. Plano: adicionar module param `pps_manual_keepalive` (bool, default on; off = manda o request PPS uma vez e nunca reenvia) guardando o `mod_delayed_work` inicial em `sec_direct_chg_pps_manual_set` **e** o reschedule no work; build throwaway (VERSION de teste, não sobrescrever `build/r8q/v4.27/`); gravar com `NO_COMPANION=1` (o teste só usa sysfs de carga built-in); reboot; com carregador PPS 25 W plugado `echo 0 > /sys/module/sec_direct_charger/parameters/pps_manual_keepalive` → `echo "9000 2000" > /sys/class/power_supply/battery/batt_pps_manual` → observar `vbyp_voltage` ~40 s. Segura >15 s = **firmware mantém** (keepalive redundante, belt-and-suspenders); cai a ~5 V em ~10–15 s = **keepalive necessário**. Religar o param como controle. Restaurar a v4.28 + reboot no fim. Ver `dc-status-e-pps-manual-v4.27`. (Usuário adiou o teste em 2026-12-27.)

### `#18` Confirmar on-device os modos restantes do `batt_fg_power` (direct charging, PowerShare)
*validação* — (2026-12-27) — o nó `batt_fg_power` (v4.28) já foi validado no aparelho: formato certo, bate exatamente com o `[FG power]` do kmsg, e sem cabo o `iin`/`vbyp` ficam **residuais** (não ~0; doc corrigida). Faltam dois modos, que exigem o hardware no estado certo: **(1) direct charging 25 W** (carregador PPS plugado, `dc_adc active=1`) — confirmar que o `iin` do fuel gauge cai a ~0 e ver o que o `vbyp` mostra (VBUS do PPS ou residual); **(2) PowerShare/OTG** (`wc_tx=1`, carregando outro aparelho) — ver se o `iin` mede a corrente que sai e o que o `vbyp` (saída do boost UNO/`VBYPSET`) reporta. Fechar as duas linhas "a conferir" da tabela da subseção `batt_fg_power` em `docs/battery-sysfs.md`. Pedido do app Mod (tela Charger test).

## Roadmap

### `#19` zram: writeback LRU da Samsung só aguenta uma zram com backing
*roadmap* — (2026-11-17, achado da filha zram0-wb do Mod, conferido no fonte) O `drivers/block/zram/zram_drv.c` guarda a zram com backing num global `g_zram` (l. 348, gravado em 452). O `zram_writeback_end_io` (l. 1332) acorda o `g_zram->wbd_wait`, não a zram do bio. Com duas zram com backing, o `zram_wbd` da outra fica em D para sempre e o reset dela trava. Também o `try_wakeup_zram_wbd(g_zram)` (l. 1139) e as checagens das l. 1549/1584 supõem uma só. Contorno atual: o Mod (companion v37) recusa writeback na zram extra quando o zram0 tem backing, e vice-versa. Conserto, se valer: acordar a zram do bio (`bio->bi_private` ou `bio->bi_disk->private_data`) e trocar o `g_zram` por estado por device.
