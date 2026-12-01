# TODO

## Consumo / standby / desempenho

### `#1` Medir a v4.7 contra as baselines (unica coisa que falta das duas ondas)
*média* — (2026-08-11, consolidado 2026-08-13) — a v4.7 esta validada e rodando; falta so **acumular 24-48 h de uso** e repetir a captura para comparar com `docs/baseline/v4.4-*` (sem otimizacao) e `v4.6-*` (primeira onda, capturada com ~15 h antes de gerar a v4.7). Criterios: (a) razao **system/user** do `Total cpu time` do batterystats, para carga parecida — o numero mais direto do efeito dos debugs de hot path; na v4.4 o UID 0 fechou `u=18m13s` contra `s=1h10m17s` em 3 h 22 min; (b) residencia de frequencia por `time_in_state` (existe desde a v4.6); (c) `compact_stall`/`compact_fail` e `pgmajfault` do `/proc/vmstat`, agora que o THP parou de tentar alocar a esmo (`thp_fault_fallback` saiu de 231.983 para 0). ⚠️ Cuidados do README da baseline: contadores do kernel zeram no boot e batterystats zera na carga (janelas diferentes, nao misturar), e a baseline da v4.4 foi tirada com a tela ligada **89,2% do tempo**, entao so vale comparar contra uso semelhante

### `#2` Desativar a deteccao de atividade do Google
*média* — (2026-08-13) — o `com.google.android.gms` e o maior gerador de wakeups por alarme: **1217 no total, dos quais 719 sao do `*walarm*:com.google.android.location.ALARM_WAKEUP_ACTIVITY_DETECTION`** (medido na v4.7, `dumpsys alarm`, 35 h de uptime). E o reconhecimento de atividade fisica (andando/correndo/dirigindo), que roda em background e acorda o aparelho periodicamente. Onde desligar: revogar a permissao **"Atividade fisica"** do Google Play Services (Configuracoes > Apps > Google Play Services > Permissoes), e/ou Configuracoes > Localizacao > Servicos de localizacao. **Verificar o efeito depois:** `dumpsys alarm | grep -A3 "Top Alarms"` — o `ALARM_WAKEUP_ACTIVITY_DETECTION` deve sumir do topo, e os wakeups do GMS devem cair de ~1217 para perto de 500. ⚠️ Conferir se algo que voce usa depende disso (contagem de passos do Google Fit, deteccao de direcao do Maps, automacoes do Bixby/Tasker que reajam a atividade) — se depender, o custo pode valer a pena. **Nada disso e kernel**

### `#3` App `com.matheus.charger`: baixar a frequência do polling de bateria
*média* — o `ChargingNotificationService` (foreground service) varre `/sys/class/power_supply/battery/` **inteiro a 1,6 Hz**. Cada varredura dispara os `pr_info` do `sec_bat_show_attrs` e transações i2c ao MFC (que respondem `-6`, sem carregador wireless acoplado): 114 linhas/s de kmsg, que enchiam o ring buffer de 1 MB em **85 segundos**. Mitigado do lado do kernel na v4.4 (buffer para 4 MB), mas a correção real é no app: intervalo de 5–10 s e ler só os atributos usados, em vez do diretório todo (adicionado 2026-08-08)

### `#4` Decidir o que fazer com o piso do little (culpado ja identificado)
*baixa* — (2026-08-11) — e o `/vendor/bin/init.qcom.post_boot.sh`, bloco `"kona")`, linha 5233: `echo 691200 > .../policy0/scaling_min_freq`. **Nao e restricao de hardware** — escrever `300000` funciona, persiste (o script roda uma vez, no boot) e o little passa a usar 300/403/518/614 MHz na hora; medido ~4,5% de residencia nas 4 freqs baixas em ~20 min de uso leve. Trade-off: o 691200 e provavelmente deliberado da Qualcomm por latencia/jank na UI, entao remover troca energia por responsividade — nao e ganho gratis, precisa de teste de uso real. **Persistir exige `service.sh` do modulo Magisk** (roda depois do post_boot); mudar no kernel/defconfig nao adianta. **Decisao de 2026-08-11: nao mexer por ora** — o teste foi revertido e o aparelho esta no valor de fabrica (691200). Se um dia valer testar, o caminho e o `service.sh`, e o criterio de aceite tem que incluir jank/responsividade, nao so residencia de frequencia

## Bateria / carga (kernel)

### `#5` (opcional, v4.4) Expor por patch em C o que só existe no device tree
*baixa* — Nada disso tem sysfs, e o DTB não chega ao device — só override no `sec_battery_dt.c` (ou, no grupo 4, no `sec_step_charging.c`). Quatro grupos, em andamento **de baixo para cima** (pedido do usuário, 2026-11-01):

1. **Swelling completo** (~24 props: `swelling_high_temp_block/recov/current/topoff`, `low_temp_1st/2nd/3rd`, `drop_float_voltage`). É a proteção contra estufamento: acima/abaixo de certas temperaturas da bateria o driver corta ou reduz a corrente, baixa a float (`drop_float_voltage`) e só volta ao normal depois da histerese (`recov`). Expor permite mexer nos limites térmicos e na float de calor/frio. É o grupo de maior risco: ele existe para proteger a célula.
2. **Fim e recomeço de carga** (`full_condition_*`, `recharge_condition_vcell/soc`). Definem quando a carga é dada por completa (tensão, SOC e corrente de corte) e quanto a bateria tem que cair para voltar a carregar. Hoje vêm do pacote do age forecast (`AGE_STEP=2` aplica `full_condition_vcell`/`recharge_vcell` do degrau). Expor deixa ajustar a janela de recarga (ex.: recarregar só abaixo de X %), independente do degrau.
3. ✅ **Correntes do SIOP** (`siop_*`). **Feito (2026-11-01, branch `siop-sysfs`):** 10 atributos `batt_siop_*` + o 1800 fixo da carga com fio ligado ao campo do DT; doc em [docs/siop-sysfs.md](docs/siop-sysfs.md), validado no aparelho em 2026-11-01 (DONE; integrado ao battctl/app Mod em 2026-11-01). O SIOP é o controle térmico do sistema (One UI): conforme o `siop_level`, o driver troca a corrente de entrada/carga por estas tabelas por tipo de cabo (com fio, HV, wireless). Hoje só o nível é gravável (`SIOP_LEVEL=100` + `SIOP_LOCK=1`); as correntes de cada nível ficam fixas no DT.
4. ✅ **Implementado em 2026-11-01 (branch `dcstep-sysfs`, kernel v4.12 provisória):** atributos `dc_step_chg_val_iout`/`val_vfloat`/`cond_vol`/`cond_soc` (graváveis, só baixar em relação ao DT) + `cond_iin`/`info` (leitura), doc em [docs/battery-sysfs.md](docs/battery-sysfs.md); validação e integração no battctl/Mod estão na seção Validação. Texto original: **Passos da carga rápida de 25 W** (`dc_step_chg_*`, direct charging PPS). Tabela de 3 passos que o `sec_step_charging.c` lê no boot. Valores do DTS r8q: `type=0x6b` (condições VOLTAGE|SOC|ONLINE|FLOAT_VOLTAGE|INPUT_CURRENT), `charge_power=22000` mW (piso de potência do carregador para entrar no DC), passos por tensão `cond_vol=4125/4250/4380` mV, por SOC `cond_soc=35/60/100` % (uma linha por degrau de age, 5×), corrente de entrada para trocar de passo `cond_iin=2045/1835/0` mA (`iin_check_cnt=3` leituras), float de cada passo `val_vfloat=4125/4250/4380` mV e corrente de saída `val_iout=5290/4090/3670` mA. Expor permite baixar a corrente da carga rápida (calor, longevidade) ou casar a float do último passo com a do degrau de age (o DT diz 4380 mV, e o aparelho está em 4340). Junto valeria `CONFIG_PD_CHARGER_HV_DISABLE=y`, sem o qual o `pd_disable` existe mas o handler inteiro está fora do build. Levantado em 2026-08-08, não decidido. **A v4.5 estabeleceu a receita** (o `batt_age_step`): enum em `sec_battery_sysfs.h` + `SEC_BATTERY_ATTR` na mesma posição relativa do array + `show`/`store`, e wrapper público quando a função alvo é `__visible_for_testing` — o custo por parâmetro agora é baixo (adicionado 2026-08-08)

## Base do kernel / toolchain

### `#6` Base do kernel — decisão parcial (2026-08-07):
*baixa* — fica no Nethunter 4.19.113 por ora (boota, em uso). Porte de stable 113→325 para esta árvore **descartado** (medido, ver DONE). A rota de atualização, se um dia valer, é consertar o boot do `~/Android/not_samsung.sm8250-4.19` (4.19.325 + KSU), que já tem o source ACK e o mesmo suporte a dongle — o usuário já testou e **não boota no S20**. Diagnóstico barato disponível: `/proc/last_kmsg` (ramoops sec_debug, 2 MB, sobrevive ao reboot) aponta o culpado do boot falho. Custo: horas; se falhar não se perde nada (adicionado 2026-08-06, atualizado 2026-08-07)

### `#7` repro-release.sh: reverter os patches do KernelSU-Next antes de reproduzir versão antiga
*baixa* — (2026-11-03) — o `tools/ksu-patches.sh` só aplica os `patches/kernelsu-next/*.patch` presentes no KDIR e pula os já aplicados; não reverte patch que saiu da lista. Reproduzir a v4.13/v4.14 num checkout cujo submódulo já tem o 0003 (v4.15) aplicado leva o 0003 junto e o build não é o da release. Contorno: `git -C KernelSU-Next checkout -- .` antes do repro; fix: o `repro-release.sh` (ou o `ksu-patches.sh`) zerar o working tree do submódulo antes de aplicar

### `#8` ThinLTO: testado e DESCARTADO — so retomar com benchmark no aparelho
*baixa* — (2026-08-12) — builda (exit 0), mas o `text` fica **+0,2%**, ou seja, o LTO praticamente nao mexeu no codigo; residente +0,7% e `Image.gz-dtb` +4,4%. E custa **quatro mudancas acopladas**: linker do kernel inteiro trocado para `ld.lld`, `MODVERSIONS` desligado (mudanca de ABI), `-j3` obrigatorio (a RAM da workstation e disputada com as VMs do PVE) e build muito mais lento. O ganho de "3-5%" **nunca foi verificado** aqui, e tamanho nao mede velocidade — se um dia for retomado, o criterio de aceite tem que ser **benchmark no aparelho**. Mapa completo dos obstaculos (incluindo o bug de `genksyms` com `union __packed` que existe na arvore desde sempre e vira erro fatal sob LTO) na memoria do projeto. Build descartado e arvore limpa; o `wirus_defconfig` nunca foi tocado

### `#9` Confirmar o hit do ccache numa 1ª build de worktree pelo build-metrics.tsv
*baixa* — (2026-11-27, atualizado 2026-11-30) — o cache-sharing worktree↔principal já foi confirmado (memória build-setup, "objeto da worktree = hit direct numa worktree nova") e desde 2026-11-30 todo build registra o hit% em `build/r8q/build-metrics.tsv` (`tools/build-metrics.sh`), então o `ccache -z/-s` manual não é mais preciso. Falta só **olhar a linha** da 1ª build de uma worktree nova no `.tsv` (deve sair ~alto, não ~0) e o tempo real; a 1ª build do principal depois de 2026-11-27 ainda é fria (~30 min). Medido no principal em 2026-11-30: incremental 97-98 % de hit

### `#10` flash-booted.sh: backup do mesmo dia sobrescreve o anterior
*média* — (2026-11-30) — o backup é `build/r8q/boot-<versão atual>-<data>.img`; como a `VERSION` não muda entre reflashes de teste, dois flashes no mesmo dia gravam o mesmo nome e o 2º apaga o backup do boot original (aconteceu no susfs: o backup pré-susfs se perdeu, reconstruído pelo git). Fix: acrescentar hora (`%H%M%S`) ou o md5 curto da partição ao nome, ou recusar sobrescrever arquivo existente

## Otimizações dos kernels de terceiros (inventário, 2026-11-03)

Levantado na tarefa do KernelSU (v4.13), **nada implementado**. Fontes: release notes dos
kernels do r8q (ZenoKernel v2.0, Shadow, Wraith, QueenX; canal `t.me/r8q_dev`) e os commits do
`notkernel-oss/not_samsung.sm8250-4.19` (`lineage-23.2..IT`, base de todos eles). Regras
para qualquer item: medir contra as baselines de `docs/baseline/` (TODO `#1`; contadores
zeram no boot e o batterystats na carga), e lembrar que o `init.qcom.post_boot.sh` reimpõe os
tunables de cpufreq no boot (memória do projeto): default de kernel só vale se o script não
mexe no mesmo atributo, senão o caminho é o `service.sh` de um módulo. O ThinLTO já foi
testado e descartado (`#8`). Mudança que altere layout de struct muda CRCs: companion e
nomount.ko se recompilam juntos.

### `#11` Teto/undervolt de GPU (Zeno 910 MHz @ 390 mV, Shadow-OC/Wraith 840, QueenX 411–900, battkeeper 305–587)
*baixa* — Origem: not `394e921ae6ab` (kona-v2-gpu.dtsi "Import not_kernel changes"), `58f38ac1e829` (`min_pwrlevel` fixo em 7), repos `Z3phery/queenX` e do Zeno (fenixistark). **Obstáculo:** a tabela é do DT, e o DT não chega ao aparelho pelo AnyKernel (o boot v2 usa a seção `dtb` stock; memória `dtb-nao-vai-pelo-anykernel`). Exigiria gravar a seção dtb do boot ou reescrever a tabela no driver kgsl em C. **Atalho sem kernel:** o lado bateria (teto à la battkeeper) sai em runtime por `/sys/class/kgsl/kgsl-3d0/max_pwrlevel`/`max_gpuclk` num `service.sh`, e dá para testar já. Risco: OC = calor e instabilidade (o Zeno recomenda cooler); UV = travamento da GPU sob carga. Medir: `gpu_clock_stats`/`gpubusy` do kgsl, temperatura (`thermal_zone*`), batterystats com carga de jogo/vídeo igual, e travamentos no `last_kmsg`

### `#12` Schedutil "Sultan" / DVFS headroom / boost de CPU (Zeno; not)
*baixa* — Origem: not `e482ce10af8a`, `1a447a610145`, `018a1eaef430`, `a1a934a58f02`, `44441270554f` (headroom capacity-aware, sem o 1,25 mágico, tunable de response time) e, no Zeno, o "HAL bypass via verify_within_limits" (Silver 300 MHz, Gold 1,8 GHz, Prime 2,42 GHz por 200 ms). **Atrito:** esta árvore usa WALT (`CONFIG_SCHED_WALT=y`) e o schedutil da Qualcomm, e o not trocou o WALT por PELT/CASS/uclamp (~400 commits), então os patches não entram isolados. O que é tunable o post_boot reimpõe. Risco: médio/alto (núcleo do scheduler; jank ou bateria). Medir: `time_in_state` por cluster, razão system/user do batterystats, `dumpsys gfxinfo` (para arquivo) em rolagem fixa

### `#13` zram: compressor lz4/zstd e swappiness
*baixa* — Origem: not (`CONFIG_ZRAM_DEF_COMP="lz4"`, 77 commits `zram:` importados da Samsung), QueenX (zram fixo em 8 GB, `swappiness=200`). Aqui só há `lzo`/`lzo-rle` (`# CONFIG_CRYPTO_LZ4/ZSTD is not set`); ligar `CRYPTO_LZ4`/`ZSTD` é só config, e a troca de algoritmo é por sysfs (`comp_algorithm`, antes do `disksize`) num script de boot. **Manter o `ZRAM_WRITEBACK`** (RAM Plus da One UI; o not não tem). Swappiness/tamanho são userspace (o Samsung `ss_*`/`vm.*` no boot), não kernel. Risco: baixo. Medir: `/proc/vmstat` (`pswpin`/`pswpout`, `pgmajfault`, `compact_stall`), `mm_stat` do zram (razão de compressão) e CPU do `kswapd0`. **Lado do kernel feito na v4.17** (`09e7978ba`: lz4/lz4hc/zstd + zswap, `docs/zram-zswap.md`); a escolha do algoritmo e o swappiness vão pela tela de swap/zram/zswap do app Mod (2026-11-16)

### `#14` TCP BBR e fq/fq_codel
*baixa* — Origem: Zeno ("Native BBR kthread"), not `93422676e7e4` (fq_codel como qdisc padrão; o not usa westwood). Aqui: `DEFAULT_TCP_CONG="cubic"` e `# CONFIG_TCP_CONG_BBR is not set`. Ligar `TCP_CONG_BBR` + `NET_SCH_FQ` (o BBR do 4.19 precisa do pacing do fq) é config pura e o default se escolhe por sysctl (`net.ipv4.tcp_congestion_control`) sem mudar o kernel de novo. Risco: baixo. Medir: `iperf3` (Wi-Fi e LTE) para um host da LAN e da internet, e latência sob carga (bufferbloat: ping durante o upload)

### `#15` kgsl: prioridade do worker, eventos em kthread, timeouts (Wraith; not)
*baixa* — Origem: not `36708536f426` (worker prio), `8214b9e599b4` (kthread para eventos), `8f72e7bd0d12` (mais ringbuffer inflight), `c7826a3eb77c`, `84df505c9c99` (snapshot desligado); Wraith "kgsl timeout changes/adjustments" (commits no repo do Z3phery). Risco: médio (GPU hang/recovery). Medir: `gfxinfo` (janky frames) e `kgsl` fault/recovery no dmesg

### `#16` Boost de CPU/DDR no toque e no top-app (not; Wraith "ddr boost")
*baixa* — Origem: not `2823aed97ecd` (boost de cpu/ddr de 500 ms), `b9964bbd0439` (boost quando processo do zygote vira top-app), `96e7057f7681` (input booster da Samsung modificado), `CONFIG_DEVFREQ_BOOST`. Este kernel já tem o input booster stock da Samsung. Risco: gasto de bateria; ganho só de responsividade. Medir: latência de abrir app (`am start -W`, display virtual) e batterystats

### `#17` Escalonador de I/O SSG da Samsung
*baixa* — Origem: not `bae231bfcd55` (SSG do G998U), `e912bcaa2ffe`/`6de3fc59a09d` (updates do S22/S23), `68ea61255242` (max available ratio 25), `a617fa15f07b` (só SSG). Aqui: deadline/kyber, sem SSG. Risco: baixo/médio (é código da própria Samsung, mas de outro SoC/firmware). Medir: AndroBench (seq/random), tempo de abertura de app frio, `iostat`/`/proc/diskstats`

### `#18` UFS a 403 MHz e HZ 100/300 (QueenX; not)
*baixa* — QueenX: UFS OC para 403 MHz e timer de 100 Hz; not: `CONFIG_HZ=300`. Aqui HZ=250. **UFS OC: não recomendo** (risco de corrupção do armazenamento, e a tabela de clock também é do DT, bloqueada como no `#10`). HZ é config pura, mas muda tudo o que é baseado em jiffies (e os `.ko` do companion se recompilam juntos). Ganho de bateria do HZ menor não medido em lugar nenhum. Medir: wakeups/s e residência de idle (`cpuidle`), batterystats em standby, jank

### `#19` `WQ_POWER_EFFICIENT_DEFAULT` e RCU lazy
*baixa* — Origem: not (`CONFIG_WQ_POWER_EFFICIENT_DEFAULT=y`, `CONFIG_RCU_LAZY=y` com ~610 commits de RCU backportados). O WQ é config pura e de risco baixo (workqueues unbound migram para CPU acordada). O RCU_LAZY **não é portável** sem o pacote de backports inteiro. Medir: wakeups no standby (baseline v4.4/v4.6) e batterystats de tela apagada

## Validação

### `#20` Validar o `rear_torch_ua` da v4.11 no aparelho (sensor de luz)
*validação* — (2026-10-24) — a v4.11 está gravada e rodando, e os atributos `rear_torch_ua`/`rear_torch_max_s` existem em `/sys/class/camera/flash/`, mas o LED ainda não foi aceso. O teste fica com a sessão que pediu o recurso: varredura de duty com o sensor de luz traseiro TCS3408 no escuro (5..50 % devem dar ~0,05..0,50 do degrau de 25 mA, com a correção de +10 µs por pulso), clamp em 1250 µA, degraus ≥ 25 mA, parada por `rear_flash`/câmera e o teto `rear_torch_max_s`. Avisar o usuário antes de acender o LED. Limitações conhecidas: o PWM para no suspend (abaixo de 25 mA com a tela apagada precisa de wakelock) e o modo EOL do tcs3407 falha se o PWM estiver ativo

### `#21` Validar a v4.18 (kmsg, quarta onda) carregando e com a câmera
*validação* — Com o aparelho descarregando e sem abrir a câmera, as fontes da quarta onda deram 0 linha/min ([finding](docs/findings/2026-11-16-kmsg-v4.18.md)). Falta capturar (1) **carregando por USB-PD**, `battery/status` = `Charging`, contra 1378/min na v4.17, com projeção de ~470/min; e (2) com a **câmera aberta e fechada algumas vezes**. Medir com `~/Android/S20FE_re/scripts/kmsg-top.py` e `tools/kmsg-onda4-proj.py`. Candidatos de uma quinta onda: `fts` `ttype(N->P)` (484/min em uso), `IB is null on release` (96/min) e suspend/resume do cnss/WLAN (~330/min) (adicionado 2026-11-16)

### `#22` Validar a v4.19 (kmsg, quinta onda) com toque e com suspend
*validação* — Gravada e medida em 2026-11-16 ([finding](docs/findings/2026-11-16-kmsg-v4.19.md)): cnss e qcacld validados (0/min com WoW ativo); touch `ttype`/`IB is null` só com pouco toque e o hotplug **sem nenhum suspend** na janela. Falta uma captura com o aparelho parado e de tela apagada por tempo bastante para suspender (`Disabling non-boot CPUs` presente) e outra com uso de toque (mão sobre a tela). Medir com `tools/kmsg-onda5-proj.py` (adicionado 2026-11-16)

## Roadmap


### `#23` zram: writeback LRU da Samsung só aguenta uma zram com backing
*roadmap* — (2026-11-17, achado da filha zram0-wb do Mod, conferido no fonte) O `drivers/block/zram/zram_drv.c` guarda a zram com backing num global `g_zram` (l. 348, gravado em 452). O `zram_writeback_end_io` (l. 1332) acorda o `g_zram->wbd_wait`, não a zram do bio. Com duas zram com backing, o `zram_wbd` da outra fica em D para sempre e o reset dela trava. Também o `try_wakeup_zram_wbd(g_zram)` (l. 1139) e as checagens das l. 1549/1584 supõem uma só. Contorno atual: o Mod (companion v37) recusa writeback na zram extra quando o zram0 tem backing, e vice-versa. Conserto, se valer: acordar a zram do bio (`bio->bi_private` ou `bio->bi_disk->private_data`) e trocar o `g_zram` por estado por device.

### `#24` Perseguir o 2º detector de root do Caixa SuperApp (decisão do usuário)
*roadmap* — (2026-11-30) — a v4.23 fechou o vetor de mountinfo do CashShield (`strstr(mountinfo,"zygisk")`; memória `mountinfo-hide-superapp`), mas o `br.gov.caixa.superapp` **ainda** dá toast + auto-SIGKILL. A sessão Hide descartou mountinfo e maps (ambos limpos para o app-uid): resta um 2º detector que **não é vetor de arquivo** — candidato mais forte é assinatura de kernel do KernelSU (o backdoor prctl que um RASP pode sondar) ou atestação server-side do Topaz (fora do alcance do kernel). Perseguir = trabalho de KSU-hiding no kernel (esconder/trocar o magic do prctl do KSU) ou RE mais funda do Topaz. **Hide reportou ao usuário; aguarda a decisão dele de seguir ou não** (respondeu na sessão Hide em 2026-12-01 — conferir lá o que foi decidido antes de abrir frente de kernel)

