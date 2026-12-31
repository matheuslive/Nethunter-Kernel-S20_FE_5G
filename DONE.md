# DONE

### `2026-12-31` Medir os contadores do kernel da v4.29 contra as baselines (parte do antigo #1)
Captura com 24,5 h de uptime e comparação em `docs/baseline/README.md` (seção v4.29): `thp_fault_fallback` em 0, falhas de suspend 17,9 %, system/user do sistema todo igual ao da v4.6. O batterystats não era comparável e segue no TODO.

### `2026-12-30` repro-release.sh: reverter os patches do KernelSU-Next antes de reproduzir versão antiga (antigo #4)
Novo `tools/ksu-reset.sh`, chamado antes do `ksu-patches.sh`: compara o working tree do submódulo com commit + patches do KDIR (index temporário); igual, não toca em nada; diferente, guarda o diff em `build/r8q/ksu-reset-<data>.patch` e zera. Testado num clone do submódulo (limpo, completo, volta para 0001+0002, submódulo vazio); não foi rodado um repro completo de versão antiga.

### `2026-12-30` Validar a quarta onda de kmsg (v4.18) carregando e com a câmera (antigo #12)
Medido na v4.29 com `tools/kmsg-onda4-proj.py`. **Carregando por USB-PD/PPS:** 0 linha/min das fontes da onda, total de 613 a 970/min (1378/min na v4.17). **Com a câmera aberta e fechada algumas vezes** (3,2 min de janela, uso concentrado em ~50 s): 0 linha/min das fontes de câmera da onda, total de 1442/min. O que a câmera ainda imprime (fora da onda): `CAM_INFO` a 269/min e `CAM_WARN` a 29/min na média da janela; os maiores são `cam_vfe_camif_lite_resource_start` (82 linhas), `msm_cam_sensor_handle_reg_gpio` (56) e `Skip Frame ... not ready` (43).

### `2026-12-30` Validar no aparelho o `icl` do `batt_pps_manual` e o safety timer (v4.29) (antigo #15)
Validado no S20 com carregador PPS de 25 W, bateria em 25-32 %.
- **`icl`:** `"9000 1000 500"` → `iin` de 477-500 mA e `vbyp` ~9,2 V por 43 s; trocando só o `icl`, 800 → ~787 mA e 300 → ~295 mA em até ~2 s; sem `icl` → ~985 mA, leitura com 3 campos. `icl` maior que `mA`, fora do passo e lixo no fim são recusados sem mudar o estado (`EINVAL` conferido pelo toybox; o `echo` do mksh mostra "I/O error").
- **`"0"`:** volta ao charge pump, ~3,3-3,5 A na bateria em ~4 s.
- **`hmt_ta_charge=0` com PPS:** 3-10 mA na bateria com o VBUS em ~9 V (medido pelo Mod).
- **Safety timer:** pausa de 60 s em carga normal (sem PPS manual), `REMAIN_TIME` 9110000 antes e 9110000 depois, e volta a descontar 10 s por ciclo. A tela física estava acesa; o estado apagado foi simulado pelo nó `battery/lcd` (`0`, restaurado para `1`), que é o `lcd_status` lido pelo cálculo.

### `2026-12-30` Descartado: piso do little (antigo #2)
Decisão do usuário: manter o valor de fábrica (691200). Registro original: (2026-08-11) — e o `/vendor/bin/init.qcom.post_boot.sh`, bloco `"kona")`, linha 5233: `echo 691200 > .../policy0/scaling_min_freq`. **Nao e restricao de hardware** — escrever `300000` funciona, persiste (o script roda uma vez, no boot) e o little passa a usar 300/403/518/614 MHz na hora; medido ~4,5% de residencia nas 4 freqs baixas em ~20 min de uso leve. Trade-off: o 691200 e provavelmente deliberado da Qualcomm por latencia/jank na UI, entao remover troca energia por responsividade — nao e ganho gratis, precisa de teste de uso real. **Persistir exige `service.sh` do modulo Magisk** (roda depois do post_boot); mudar no kernel/defconfig nao adianta. **Decisao de 2026-08-11: nao mexer por ora** — o teste foi revertido e o aparelho esta no valor de fabrica (691200). Se um dia valer testar, o caminho e o `service.sh`, e o criterio de aceite tem que incluir jank/responsividade, nao so residencia de frequencia

### `2026-12-30` Descartado: ThinLTO (antigo #6)
Decisão do usuário: não retomar. Registro original: (2026-08-12) — builda (exit 0), mas o `text` fica **+0,2%**, ou seja, o LTO praticamente nao mexeu no codigo; residente +0,7% e `Image.gz-dtb` +4,4%. E custa **quatro mudancas acopladas**: linker do kernel inteiro trocado para `ld.lld`, `MODVERSIONS` desligado (mudanca de ABI), `-j3` obrigatorio (a RAM da workstation e disputada com as VMs do PVE) e build muito mais lento. O ganho de "3-5%" **nunca foi verificado** aqui, e tamanho nao mede velocidade — se um dia for retomado, o criterio de aceite tem que ser **benchmark no aparelho**. Mapa completo dos obstaculos (incluindo o bug de `genksyms` com `union __packed` que existe na arvore desde sempre e vira erro fatal sob LTO) na memoria do projeto. Build descartado e arvore limpa; o `wirus_defconfig` nunca foi tocado

### `2026-12-30` Descartado: UFS a 403 MHz e HZ 100/300 (antigo #13)
Decisão do usuário: não seguir. Registro original: QueenX: UFS OC para 403 MHz e timer de 100 Hz; not: `CONFIG_HZ=300`. Aqui HZ=250. **UFS OC: não recomendo** (risco de corrupção do armazenamento, e a tabela de clock também é do DT, bloqueada como no teto de GPU). HZ é config pura, mas muda tudo o que é baseado em jiffies (e os `.ko` do companion se recompilam juntos). Ganho de bateria do HZ menor não medido em lugar nenhum. Medir: wakeups/s e residência de idle (`cpuidle`), batterystats em standby, jank

### `2026-12-28` Conferir com 24 h de uptime se a detecção de atividade do Google ainda acorda o aparelho (antigo #15)
Sumiu. Na v4.28 com 24,2 h de uptime, o `ALARM_WAKEUP_ACTIVITY_DETECTION` não aparece no `dumpsys alarm` (na v4.7 eram 719 em 35 h, ~20/h). O GMS caiu de 1217 wakeups em 35 h (~35/h) para 451 em 24,2 h (~19/h). O que resta: 254 em `*walarm*:null` (alarme sem nome, origem não identificada; não dá para excluir que parte seja a mesma função) e 146 em `GmsAlarm:NetworkLocationScanner`. Causa do sumiço não investigada.

### `2026-12-27` Validar a v4.19 (kmsg, quinta onda) com toque e com suspend (antigo #20)
Medido na v4.28, que mantém a quinta onda: no `dmesg` de ~38 min de uptime, 70 suspends (`Disabling non-boot CPUs`) e 0 linhas de hotplug de CPU (`shutdown`/`is up`/`killed`/`no longer affine`). Touch: 0 `ttype(` e 0 `IB is null` no kmsg, com transições N/P registradas no `/proc/tsp_msg` (5 no buffer), ou seja, elas ocorreram e ficaram só no `sec_tsp_log`. Uso de toque leve, não uma rajada como a da v4.18.

### `2026-12-27` zram: compressor lz4/zstd e swappiness (antigo #11)
Lado do kernel na v4.17 (`09e7978ba`); a escolha ficou no app Mod. Conferido no S20 em 2026-12-27: `zram0` em `zstd`, `swappiness` 160.

### `2026-12-27` Obsoleto: baixar o polling do app `com.matheus.charger` (antigo #3)
O app foi aposentado e desinstalado (substituído pelo Mod, ver o DONE do `~/Android/mod`); `pm path` não o encontra no S20. O polling do Mod já trata os nós caros só sob demanda.

### `2026-12-27` Duplicado: validar o `rear_torch_ua` (antigo #18)
O teste é do `~/Android/S20FE_re` e segue aberto no TODO de lá ("LED traseiro: testar o `rear_torch_ua` no aparelho"), com roteiro mais completo. **Não foi validado ainda**; saiu daqui só para não ficar em dois lugares.

### `2026-12-27` Descartado: perseguir o 2º detector de root do Caixa SuperApp (antigo #24)
Decisão do usuário: não seguir. A v4.23 fechou o vetor de mountinfo do CashShield, mas o `br.gov.caixa.superapp` ainda bloqueava por um 2º detector que não é vetor de arquivo (candidatos: assinatura do KernelSU ou atestação server-side do Topaz). Memória `mountinfo-hide-superapp`.

### `2026-12-27` v4.28: nó RO `batt_fg_power` (potência do MAX77705) para a tela Charger test
Pedido do app Mod (via a mãe do Mod), implementado por filha (branch `fg-power-sysfs`) e integrado pela mãe. Nó RO `/sys/class/power_supply/battery/batt_fg_power` = uma linha `isys_mA isysavg_mA vsys_mV iin_mA vbyp_mV`, leitura fresca do fuel gauge numa seção sob o `i2c_lock`, sem kmsg, `EIO` em falha; ponte `max77705_fg_get_power()` (`include/sec_fg_power.h`) no estilo do `vcell_now`. Doc com a tabela de fonte por modo em `docs/battery-sysfs.md`. Gravado (v4.28, `flash-booted.sh`, companion junto) e reiniciado no S20: **validado** — bate exato com o `[FG power]` do kmsg; achado on-device: sem cabo `iin`/`vbyp` ficam residuais (não ~0), doc corrigida. Commits `0477aaec7` (feature), `305c5be8a` (changelog), `ba5160c47` (doc). Pendente on-device: direct charging e PowerShare (TODO `#22`).

### `2026-12-27` Validar no aparelho a v4.27 (5V-only com PPS + PPS manual) (antigo #21)
v4.27 gravada (`flash-booted.sh --write`, companion v4.27 junto) e validada no S20 em 2026-12-27, com carregador PPS 25 W plugado. Os dois pedidos do app Mod (tela Charger test) passam.
- **5V-only** (`fb1f29ca7`): `echo 1 > afc_disable` → PPS cai a 5 V (`vbyp_voltage` ~4,7 V), `direct_charging_status` 1→0 em ~5 s, estável; `echo 0` → volta a 9 V/PPS. OK.
- **PPS manual** (`4fba5480d`): prova direta de carga pelo buck — com `batt_pps_manual` ligado, `dc_adc` `active=0` + `direct_charging_chg_status=NO_CHARGING` (PCA9468 off), `current_now` ~2,3 A. A tensão acompanha os setpoints e segura ≥ 1 min; o range 3,3–11 V inteiro funciona subindo em degraus (um salto grande de uma vez, ex. 7→11 V, dá EIO em `sec_pd_select_pps` — não é bug nem limite; o app sobe gradual e relê o nó em erro).
- Correção de expectativa do roteiro: `direct_charging_status` lê `pd_list.now_isApdo` (=1 em PPS manual, porque PPS é APDO), **não** o charge pump — a expectativa de `=0` estava errada. `vbyp_voltage` congela (stale) fora do direct charging. Memória `dc-status-e-pps-manual-v4.27`.
- Resultado repassado à mãe do app Mod. O keepalive software vs. firmware do MAX77705 não ficou isolado neste teste (`pps-keepalive-pca9468-so-le-adc` segue a confirmar).

### `2026-12-01` flash-booted.sh: backup do mesmo dia não sobrescreve mais o anterior
O backup era `build/r8q/boot-<versão>-<data>.img` e, como a `VERSION` não muda entre reflashes de teste, dois flashes no mesmo dia gravavam o mesmo nome (perdeu-se o backup pré-susfs, reconstruído pelo git). Fix: acrescentar o md5 curto da partição ao nome (`boot-<versão>-<data>-<md5[:8]>.img`) e pular a cópia se o arquivo já existir (mesma partição = bytes idênticos). Keyar pelo conteúdo, não pela hora, evita duplicar o mesmo boot e nunca sobrescreve boots diferentes. `bash -n` OK.

### `2026-11-16` Validar a v4.20: zram writeback com backing no SD ext4 (antigo #25)
Validado pelo Mod às 23:31.
- `zram1` ligado com writeback de 2048 MB em `/data/adb/sd/.memvirt/zram-wb.img` (`loop44`).
- dmesg: `zram_pin_backing_file backing file not on f2fs (magic 0xef53), not pinned` + `setup backing device /dev/block/loop44`.
- `memvirt zram-wb` gravou 752 páginas (`bd_stat`); a RAM do zram caiu de 22,8 para 21,3 MB.
- Desligou limpo às 23:32:43: zram1 removido, loop solto e arquivo apagado.

### Build local funcional do kernel Nethunter (`4.19.113-Nethunter_WirusMOD_r8q_v4.1`): resolvidos deps do host (bison/flex/libelf-dev), submodules CAN, e o fix do `-Wunused-function` que o `gcc-wrapper.py` da QCOM tornava fatal
2026-08-06 (commit cffff32f1)

### `build.sh` endurecido (set -euo pipefail, saída dentro do repo, remoção dos export inertes LLVM/CC/LD)
2026-08-06 (commit 5b3c23d09)

### Packaging separado: zip **kernel-only** (não toca partição read-only) + **módulo Magisk companion** (.ko/hid/init via overlay.d+magic mount)
2026-08-06 (commit d61e3ce26)

### `docs/diff-stock-vs-nethunter.md`: diff de config stock (via `/proc/config.gz` por SSH) vs Nethunter, categorizado
2026-08-06 (commit 9affaf518)

### Comparação dos 3 kernels (stock / Nethunter / not_samsung 4.19.325+KSU) e do driver qcacld (o `not` já tem monitor mode no source; porte desnecessário)
2026-08-06

### Diagnóstico completo do monitor mode no wlan0 interno (QCA6390): entra em monitor (radiotap) mas fixar canal deadlocka o driver → inviável para captura; dongle USB é o caminho
2026-08-06 (ver memória do projeto)

### Correção do BadBT (HIDP/BNEP):
o commit `aa54a27eb` descomentou as linhas no `net/bluetooth/Makefile` mas as opções seguiam `is not set` no defconfig → nada compilava. Habilitado `BT_HIDP`/`BT_BNEP` (+ VLAN 802.1Q, que destravou o `BRIDGE_VLAN_FILTERING` já presente porém descartado). Validado no device: com BT ligado, `/proc/net/protocols` lista HIDP/BNEP/RFCOMM/L2CAP — 2026-08-07 (commit fad6f44d0)

### Limpeza do defconfig:
removidos 17 símbolos que nenhum Kconfig da árvore define (`ZFS`, `AUFS_FS` — quem cobre o chroot é `OVERLAY_FS`, `CIFS_SMB2`, 12× `KEYSPAN_*`…), `BLK_DEV_LOOP_MIN_COUNT` de volta a 48 (stock), `MODULE_FORCE_UNLOAD`/`BINFMT_MISC` on, sintaxe `=n` → `# is not set` — 2026-08-07 (commit fad6f44d0)

### `build.sh`: strip dos `.ko`
(`--strip-debug`; can327.ko 495K→26K) e nota sobre ccache incompatível com `-g` — 2026-08-07 (commit f0f16d162)

### Modularização dos drivers de dongle
(30 drivers realtek OOT/ath/rt2x00/mt76/zd1211rw/… `=y`→`=m`): ~7 MB de kernel residente a menos; `cfg80211`/`mac80211` seguem built-in. `DEBUG_INFO` desligado (vmlinux 690→61 MB, destrava ccache; build incremental 17min→1min). Renomeado para `NetHunter_matheuslive_r8q_v4.2`. Companion agora roda `depmod` e traz o helper `usbwifi` — 2026-08-07 (commit 34e4972d3)

### Fix `rtl8188eus`: parava de consumir símbolos do `rtl8812au`
(`rtw_change_ifname`/`NULL_hdl`) — só linkava built-in por resolução cruzada no `vmlinux` (executava código de outro fork sobre `_adapter` de layout diferente); MODPOST acusou ao virar `=m` — 2026-08-07 (commit 26ae8c1c0)

### Firmwares dos dongles no companion
(`system/vendor/firmware`, 25 arquivos/580 KB): via fallback do user helper → `/vendor/firmware` (nenhum driver usa `request_firmware_direct`). Descoberto que o AR9271 nunca teria funcionado no template — driver pede `ath9k_htc/htc_9271-1.4.0.fw`, template tinha `htc_9271.fw` solto (mesmos bytes, nome/path errados) — 2026-08-07 (commit 2378105f8)

### `2026-08-07` Descartado o porte de stable 4.19.113→325 para esta árvore:
medido — 17.405 commits, 24% dos hunks só aplicam com fuzz em `ext4`/`dwc3`/`conntrack`. Fuzz em patch de segurança = árvore Frankenstein não-bootável. Rota realista continua sendo o `not_kernel` (que já boota o source ACK), não patch cru aqui

### `2026-08-07` Flash validado:
v4.2 bootou, root Magisk preservado (AnyKernel faz hexpatch `skip_initramfs`, boot.img v2, ramdisk intacto). Auditado o que o zip kernel-only realmente faz — e que o **DTB do repo NÃO chega ao device** (boot v2 usa a seção `dtb` stock, que o AnyKernel só faz `magiskboot dtb patch`; `dtb.img`/`dtbo.img` gerados são órfãos, só úteis por fastboot/Odin)

### `2026-08-08` Kernel v4.3 + módulo Magisk de bateria
`CONFIG_ENG_BATTERY_CONCEPT=y` (destrava os ~20 `batt_tune_*` no sysfs, confirmado no objeto compilado e no aparelho) e `OTG_ILIM` 900→1500 mA no `max77705_charger.c`. Módulo novo `packaging/magisk-battery/` → `nethunter-battery-r8q.zip`: CLI `battctl` (22 parâmetros + 3 chaves de módulo), aplicação no boot, config em `/data/adb/nethunter-battery.conf` com seção própria para o configurado

### `2026-08-08` `build.sh` publica e poda sozinho
os três zips vão para a raiz do repo (symlink) e para a raiz do SD externo do S20 (`scp`, mount descoberto pelo UUID), e em ambos fica só a build mais recente de cada zip

### v4.5: `batt_age_step` — patch em C que expõe o degrau de age forecast
2026-08-08. O que rebaixa a tensão máxima conforme os ciclos é o `sec_bat_aging_check()`, que escolhe o degrau na tabela `battery,age_data` do DTS e chama `sec_bat_set_aging_step()` (rebaixa float, `swelling_normal_float_voltage`, recarga e condição de cheio de uma vez). **Não havia sysfs para desligá-lo nem para fixar o degrau** — só `battery_cycle`/`battery_cycle_test` —, então não dava para fazer pelo módulo Magisk. Patch: `BATT_AGE_STEP` no enum + `SEC_BATTERY_ATTR(batt_age_step)` (mesma posição relativa nos dois, senão saem de sincronia), `show` devolvendo só o degrau (para a releitura do `wr` do battctl ecoar o escrito) e `store` chamando a função direto, **retornando `-EINVAL`** em step inválido — é o único atributo deste sysfs em que o código de retorno do write vale. Exposto como chave `AGE_STEP` no `battctl`, aplicada depois do `BATTERY_CYCLE` (vence se ambos estiverem no conf). **Armadilha:** `sec_bat_set_aging_step()` é `__visible_for_testing`, que expande para `static` sem `CONFIG_KUNIT` (o `#define` vazio na linha 33 do `sec_battery.c` está dentro de um `#if defined(CONFIG_KUNIT)`) — declarar `extern` no header quebra o build com "static declaration follows non-static declaration"; resolvido com o wrapper público `sec_bat_force_aging_step()` no próprio `sec_battery.c`

### nftables da v4.4 validado no aparelho pelo `iptables-nft`
2026-08-08. O Termux **não empacota `nftables`** (nem o TUR): só `libnftnl` 1.3.1. O caminho que serve é o `iptables` 1.8.13, que traz o `iptables-nft` — justamente o consumidor do `NFT_COMPAT` e o backend padrão do Kali. Teste: `iptables-nft --version` reporta `(nf_tables)`, e criar chain isolada + regra (`-N CLAUDE_TEST`, `-A ... -p tcp --dport 12345 -j DROP`) funcionou com leitura de volta e contadores; `ip6tables-nft -L` responde, confirmando a família ip6. Chain removida depois, sem resíduo. O warning `iptables-legacy tables present` é esperado: o `netd` do Android usa o backend legacy, que fica separado. Para o `nft` puro sobram duas rotas, nenhuma imediata: compilar no Termux (deps todas no repo — `libmnl`, `libnftnl`, `libedit`, `readline`, `bison`, `flex`, `clang`; o `gmp` que falta não é mais dependência do nftables desde a 0.9) ou o chroot em `/data/local/nhsystem/kalifs`, que existe mas está desmontado e sem o app `com.offsec.nethunter` instalado

### Pós-boot da v4.4 validado no aparelho
2026-08-08. O swap do `modules_update` aconteceu (o diretório sumiu) e o magic mount publicou os três binários em `/system/bin` (`battctl`, `usbwifi`, `hid-keyboard`), os 36 `.ko` em `/system/lib/modules` e os firmwares em `/vendor/firmware/ath9k_htc/`. Bateria: `siop_level` 444, 20 `batt_tune_*`, e o `service.sh` registrou no log a aplicação de `FULL_CAPACITY=0` / `FLOAT_VOLTAGE=4270` / `SIOP_LEVEL=100`. Features novas vivas: `cp210x` em `/sys/bus/usb-serial/drivers/`, squashfs em `/proc/filesystems`, 100 símbolos `nf_tables` e `register_kprobe` no `kallsyms`. **Buffer de log: 9.695 → 37.545 linhas retidas (3,9×, bate com o 4× calculado).** Sem panic no `last_kmsg`; os únicos erros do boot são `binder: transaction failed` (rotina) e `vaultkeeper: Error into TA side (-10029/KnoxGuard)`, consequência esperada do KNOX desligado no defconfig. Isto fecha o item "reiniciar e conferir o pós-boot dos dois módulos"

### Auditoria de estado (kernel v4.3 no aparelho) + v4.4 de defconfig
2026-08-08. Aparelho saudável: sem panic/Oops (as "32 ocorrências" no `last_kmsg` eram `DEBUG:` do AVB casando com o grep de `BUG:`), SELinux Enforcing sem denial nosso, HIDP/BNEP/RFCOMM/L2CAP e VLAN vivos, 20 `batt_tune_*` no sysfs, 36 `.ko` com `modules.dep`, firmware `ath9k_htc` com os nomes certos. **Achado principal:** o ring buffer do kernel rodava inteiro em **85 s** (9695 linhas, 114 linhas/s) — causa é userspace, o `ChargingNotificationService` do app `com.matheus.charger` varrendo `/sys/class/power_supply/battery/` a 1,6 Hz (cada varredura dispara os `pr_info` do `sec_bat_show_attrs` + i2c ao MFC, que responde `-6` sem carregador wireless). Os `-6`/`-22` do `dmesg` são benignos: driver perguntando por hardware ausente

### v4.4: `LOG_BUF_SHIFT` 17→22 e quatro lacunas de config
2026-08-08. O buffer efetivo **já era 1 MB, não 128 KB**: `log_buf_add_cpu()` soma `(NR_CPUS-1) × LOG_CPU_MAX_BUF_LEN` = 7 × 128 KB quando isso passa de metade do `__LOG_BUF_LEN`; por isso 17→20 daria só 1,8×. Com 22 o `cpu_extra` (896 KB) deixa de contribuir (≤ 2 MB) e o buffer fica em 4 MB fixos = 4× o de hoje, ~5,5 min de histórico, +3 MB de RAM. Junto entraram `USB_SERIAL_CP210X=y` (CP2102 por OTG — CH341/FTDI/PL2303 já estavam, só ele faltava), `KPROBES=y`, **nftables** (36 símbolos, com `NFT_COMPAT` que é o que o `iptables-nft` do Kali usa) e **squashfs** (XZ/ZSTD/LZ4/LZO/xattr). Validado no `System.map` do build: `nf_tables_module_init`, `nft_compat_module_init`, `cp210x_*`, `squashfs_*`, `register_kprobe`. Kernel 22,09 → 22,22 MB

### `2026-08-08` Fix do caminho dos binários nos dois módulos Magisk
`system/xbin` nunca foi montado pelo Magisk 30700 (o diretório nem existe em A13), então `battctl`, `hid-keyboard` e `usbwifi` jamais chegaram ao PATH; movidos para `system/bin`. Os instaladores passaram a publicar tudo sem exigir reboot (`/debug_ramdisk` + overlayfs para o firmware)

### v4.6 — primeira onda de otimização de velocidade/bateria
, validada no aparelho. `DEBUG_QSPINLOCK_OWNER` off (o `arch_spinlock_t` voltou de 16 para 4 bytes; todo `spinlock_t` do kernel usa esse tipo, então `task_struct`/`runqueue`/`inode`/`dentry` encolheram junto), `SEC_DEBUG_SCHED_LOG` off (gravava ~7 campos + leitura de clock a cada context switch e em 4 pontos de IRQ), `DEFAULT_IOSCHED` cfq→deadline, `DEFAULT_TCP_CONG` bic→cubic, `CPU_FREQ_STAT=y` (sem ele o `time_in_state` vinha vazio e não havia como medir). Confirmado no boot: `[deadline]` no sda, `cubic`, `time_in_state` respondendo em 17/18/20 degraus, `/proc/last_kmsg` preservado, 33 módulos com vermagic v4.6, zero panic/call trace no dmesg — 2026-08-10 (commits 598fe56ed, 80632f772)

### Bug latente do source Samsung exposto pela v4.6:
`SEC_DEBUG_SUMMARY` tem `depends on SEC_DEBUG_SCHED_LOG` e caiu junto, mas `sec_set_mdm_summary_info()` — definida em `sec_debug_summary.c` — é chamada em `mhi_pm.c:264,1088` sob `SEC_DEBUG_MDM_FILE_INFO`, símbolo sem dependência declarada entre os dois → link quebrado. Resolvido desligando o `MDM_FILE_INFO` (é `default n` e `(DEPRECATED)`, só alimenta a tela de UPLOAD mode, que não roda aqui). Os outros 6 símbolos globais do arquivo referenciados de fora têm stub correto — 2026-08-10 (ver memória do projeto)

### Armadilha de build descoberta:
diretório vazio homônimo ao defconfig (`wirus_defconfig/`) na raiz do repo faz o `make` pular a geração do `.config` **em silêncio** e buildar com a config antiga — custou dois ciclos de build. O tell no log é a ausência de `configuration written to .config`. Validar sempre por `out/.config`, nunca pelo defconfig editado — 2026-08-10 (ver memória do projeto)

### `2026-08-10` `AGE_STEP` da v4.5 validado no aparelho
(o recurso existia desde a v4.5 mas nunca tinha rodado): `get` devolveu `4` com float em 4270 mV; `set 0` levou a float a **4380 mV** e o dmesg registrou `BATT_AGE_STEP(0/4) float(4380mV)` — o `0/4` confirma `num_age_step=5` como o DTS indica; step inválido (`7`) foi **rejeitado**, diferente do resto deste sysfs. Revertido para `4` ao fim do teste (aparelho estava descarregando, então a float não teve efeito prático)

### Baseline da v4.4 capturada e versionada
em `docs/baseline/` antes do flash, com README explicando as duas janelas (contadores do kernel = 46 h de uptime; batterystats = 3 h 22 min desde a última carga) — 2026-08-10 (commit 80632f772)

### v4.7 — segunda onda no defconfig.
`TRANSPARENT_HUGEPAGE_ALWAYS`→`MADVISE` (o item com evidência mais forte: medido na v4.6, o THP estava em `[always]` e **nunca** alocava — `thp_fault_alloc=0`, `AnonHugePages=0 kB`, 231.983 fallbacks; tentava em todo fault anônimo e falhava sempre, porque a memória vive fragmentada) + `IOMMU_DEBUG`, `QCOM_GPI_DMA_DEBUG`, `USB_DEBUG_DETAILED_LOG`, `SEC_DEBUG_APPS_CLK_LOGGING` e `SEC_DEBUG_FPUT_WATCHDOG` off. Build passou **de primeira** — a verificação prévia de dependências evitou os ciclos perdidos da v4.6 — 2026-08-11 (commit a9f698891)

### `2026-08-11` Três itens do plano da segunda onda descartados na verificação
(o motivo vale mais que a mudança): `SCHED_DEBUG=n` quebraria as escritas de `sched_tunable_scaling`/`sched_latency_ns`/`sched_wakeup_granularity_ns` do próprio `init.rc` do AOSP (linhas 336-338), que estão sob o `#ifdef` em `kernel/sysctl.c`, e tiraria três recursos do perf HAL da QCOM; `SCHEDSTATS=n` quebraria o `atrace.rc` e o `llkd`; `SEC_DEBUG_TSP_LOG=n` quebraria o **link** (`sec_debug_tsp_command_history()` chamada sem guarda em `sec_cmd.c:339`, com o header só incluído sob o `#ifdef` — mesmo padrão do `sec_set_mdm_summary_info` da v4.6)

### Piso de frequência do little: culpado identificado.
É o `/vendor/bin/init.qcom.post_boot.sh`, bloco `"kona")`, linha 5233. Não é restrição de hardware — escrever 300000 funciona e persiste. Achado colateral que mudou o plano: **todos** os tunables de schedutil (`up`/`down_rate_limit_us`, `hispeed_freq`, `pl`) saem desse mesmo bloco, conferidos um a um contra o runtime, logo não são ajustáveis por defconfig. Testado e **revertido** a pedido; decisão de não mexer — 2026-08-11 (commits b00152595, c8e1ae045)

### `2026-08-11` v4.7 validada no aparelho.
`enabled: always [madvise] never` e, o número que fecha o caso do THP: **`thp_fault_fallback = 0`** em 27 min de uptime, contra 231.983 acumulados na v4.6 (~257/min, o que daria ~6.900 no mesmo intervalo). Zerou sem perder nada, já que `thp_fault_alloc` sempre foi 0. Resto limpo: 33 módulos com vermagic v4.7, **zero** panic/oops/call trace, touchscreen logando normal via `[sec_input]` com `Cal_flag:Success` (o `SEC_DEBUG_TSP_LOG` foi preservado de propósito), USB sem erro, 11 input devices, e `[deadline]`/`cubic`/`time_in_state` preservados da v4.6

### `2026-08-12` ThinLTO testado e descartado com dados.
Builda (exit 0) depois de vencer quatro obstáculos, mas o **`text` fica +0,2%** — o LTO praticamente não mexeu no código; residente +0,7%, `Image.gz-dtb` +4,4%. Custo: `ld.lld` no lugar do GNU ld (linker do kernel inteiro), `MODVERSIONS` off (ABI), `-j3` obrigatório e build muito mais lento. Ganho jamais verificado — tamanho não mede velocidade, então a decisão foi **não adotar** e manter a v4.7. Descobertas do caminho: (a) `arch/arm64/Kconfig:116` faz `select HAVE_ARCH_PREL32_RELOCATIONS if !LTO_CLANG`, o que torna os `__crc_*` absolutos e faz o lld rejeitá-los; (b) o `genksyms` **falha desde sempre** com `union __packed` por valor — ≥5 símbolos no `gsi.c` —, warning inofensivo sem LTO e erro fatal com ele; (c) os crashes do clang em arquivos aleatórios **não eram bug do compilador** (cada um compila 3/3 isolado), e sim pressão de memória, com ~12 dos 23 GB presos nas VMs do PVE. Build apagado, árvore limpa, `wirus_defconfig` intocado

### `2026-08-12` Dreno de standby diagnosticado — em duas rodadas, porque as duas primeiras conclusões estavam erradas.
Resultado correto: (1) o **Bluetooth** custa ~42% do uptime (`hal_bluetooth_lock` 14,86 h + `qup_uart` 14,98 h de 35,1 h) e a causa é a **Mi Band** por BLE/GATT, mantida pelo `com.mc.miband1` (cliente GATT `appIf: 6`, `NotifyService` ativo) — não é "BT ligado à toa"; (2) o **NFC** segura o wakelock **~98% do tempo em que está ligado** (47 min de wakelock nos 48 min ligados após o boot; `disable()` às 08-11 13:18). Consumo de tela apagada: 63% em 8h59m ≈ 7%/h. Três lições de método: `active_since` é foto do instante e não taxa; `total_time` só vale normalizado pelo tempo em que o subsistema esteve **ligado**, não pelo uptime; e `ConnectionState: STATE_DISCONNECTED` fala dos perfis **clássicos** (A2DP/HSP) e nada diz sobre BLE — para BLE, olhar `GATT Client Map` — [[dreno-de-standby-nfc-e-mi-band]]

### `2026-08-12` Falhas de suspend reclassificadas para baixa prioridade.
O `last_failed_dev` é o `0000:01:00.0` = **`cnss_pci`** (WLAN QCA6390) com errno −16 (EBUSY): contenção normal com WiFi ativo, não defeito — o dmesg mostra `cnss: Runtime suspend`/`Runtime resume` operando certo. O padrão que de fato importa é outro: o device **suspende e acorda em 0,25–0,33 s**, e `[timerfd]` tem `wakeup_count` **12276**, idêntico ao número de suspends bem-sucedidos — todo suspend é encerrado por timer de userspace. Quem acorda: `com.google.android.gms` 1217 wakeups (719 de `ALARM_WAKEUP_ACTIVITY_DETECTION`) e `aodservice` 1092

### v4.8 — `wmon`: monitor mode + airodump-ng no companion
2026-08-13 (commits d99f8938d, c808a7186). Script `packaging/magisk/system/bin/wmon`, roda sob demanda no Termux como root. **Autodetecta a interface** (pedido do usuário): prefere o dongle USB `wlan1` (caminho estável — `iw set monitor`, hopping/injection livres, restaura para `managed` ao sair) e cai no `wlan0` interno só como fallback (via `con_mode=4`). No interno impõe as travas que a memória do projeto exige: **canal fixo obrigatório** (`-c`, pois o hopping deadlocka o qcacld em D-state → hard reboot), exige `wlan0` já `operstate=up` antes do `con_mode=4` (o `ip link up` em monitor trava) e restaura com `con_mode=0` + `svc wifi disable/enable` via `trap`. Resolve `iw`/`airodump-ng` no PATH e, como fallback, no prefixo do Termux + chroot, setando `LD_LIBRARY_PATH` quando o binário é do Termux (sudo zera o PATH). Integrado ao `customize.sh` (permissão + publish sem-reboot no `/debug_ramdisk`) e ao README. Bump para v4.8 mantém o vermagic dos `.ko` em sincronia. Build limpo (exit 0), 33 `.ko`, os três zips gerados e **entregues no SD do S20 e na raiz do repo** (v4.7 podada dos dois lados); `wmon` confirmado dentro do companion zip e `module.prop` com `version=v4.8`

### v4.8.2 — monitor mode interno da QCA6390: causa-raiz + destravamento (Fases 0+1)
2026-08-16 (branch `monitor-qca6390-fix` merjado por fast-forward na `nethunter-13.0`, HEAD 04422d75b, pushado). Investigação a fundo confirmou **na fonte** que o deadlock **não é do nosso código**: `iw set channel` no monitor (`__wlan_hdd_cfg80211_set_mon_ch`, sob `rtnl_lock`) → `sme_roam_channel_change_req` → **VDEV_RESTART** que o firmware da QCA6390 nunca responde → `target_if_vdev_mgr_rsp_timer_cb` → `qdf_trigger_self_recovery(VDEV_START_RESPONSE_TIMED_OUT)` → SSR trava → hard reboot (o próprio driver documenta em `wlan_hdd_main.c:8026`). Patches: **0-A** early-return de mesmo canal (mata o freeze do airodump); **0-B** pular o self-recovery no timeout de vdev **monitor** (`target_if_vdev_mgr_rx_ops.c`, checando opmode) → converte o hard-reboot em erro recuperável; **1-C** pular a transição DBS no monitor. Fase 2-E (PE session de monitor) **já estava in-tree** (`lim_mon_init_session`); Fase 1-D (forçar START) descartada. **Validado no aparelho:** entra em monitor (até de `wlan0` DOWN) e o `iw set channel` agora **falha limpo com `-110` em vez de travar** (sem `reboot -f`), mas a captura em canal arbitrário é **impossível — muro de firmware confirmado** (o FW não emite VDEV_UP; alinha com o ath11k mainline ter desabilitado monitor na mesma QCA6390). Detalhes em [[monitor-mode-wlan0]]

### wmon: flag `-t`, endurecimento do caminho interno e default `wlan1`; `service.sh` carrega ath9k_htc no boot
2026-08-16. `wmon -t` = self-test do monitor interno (roda a sequência que travava com `timeout`, conta frames por `rx_packets`, restaura e dá veredito). O `wmon -c` interno passou a **partir de `wlan0` DOWN** antes do `con_mode=4` — evita o **vazamento de refcount de netdev** (`unregister_netdevice: waiting for wlan0 to become free`, stack `hdd_driver_mode_change→hdd_close_all_adapters→unregister_netdev`) que travava a troca de modo quando a STA estava ativa (custou um reboot no teste). E o **default do `wmon` virou sempre `wlan1`** (sem fallback pro interno; `wlan0` só com `-i wlan0` ou `-t`). Novo `service.sh` (Magisk late_start) carrega o `ath9k_htc` no boot via `usbwifi`, pro AR9271 virar `wlan1` no hotplug sem rodar `usbwifi` na mão. Tudo empacotado na v4.8.2, entregue no SD, commitado e pushado

### `~/moncap` apagado do device
2026-08-18. O helper antigo de monitor mode no rádio interno (`/data/data/com.termux/files/home/moncap`, 1765 B, de 06/08) foi removido: ele fazia `con_mode=4` + `iw set channel`/`freq` no `wlan0`, exatamente a sequência que trava o qcacld em D-state (hard reboot) — e desde a v4.8.2 o caminho suportado é o `wmon` do companion, que já impõe as travas e tem default `wlan1`. Conferido antes de apagar: cópia única (nada em `/sdcard` nem em outro lugar do prefixo do Termux) e sem referência no `.bashrc`. Ficaram no device os resíduos das execuções antigas (`/data/local/tmp/mon-1786053216.pcap` 24 B, `mon-1786146722.pcap` 15 KB e `moncap.err` 194 B), inofensivos

### Infra de dongle USB validada no aparelho (o que faltava do item de monitor mode)
2026-08-16. Confirmado com dois dongles plugados: **AR9271** (`0cf3:9271`, ath9k_htc) — driver carrega e firmware transfere, mas falha a init de HW por energia (virou item no TODO); **RTL8188SU** (`0bda:8171`) — **sem driver** nesta árvore. A infra (companion, `usbwifi` casando VID:PID, firmwares em `/vendor/firmware`) funciona; o que resta é hardware (energia do OTG) e o boot do `service.sh`, agora em itens próprios no TODO. Matriz de chips suportados e o quirk do AR9271 em [[dongles-usb-suportados]]

### `2026-10-24` v4.10: menos spam no kmsg e lanterna de 25 mA no RT8547
O kmsg corria a ~4000 linhas/min. O `kernel/signal.c` não loga mais o SIGSEGV de fault em 0 no system_server, que é a checagem implícita de suspend do ART (`bff174af2`). O `battery_v2` perdeu o `#define DEBUG` de seis arquivos e passou os prints de leitura do sysfs/get_property para `pr_debug` (`fd873d231`). No RT8547, o valor 2000 do `rear_flash` agora dá o degrau 0, de 25 mA (`165c0afdb`). Ficaram como residual os prints de erro genéricos `get ext_psp (-22)` e `MULTI_CHARGER_MODE (-22)`, ~650 linhas/min cada. O build final foi limpo e a -j5, porque havia objetos compilados durante a janela de segfaults do host. Gravado no S20 e validado: `uname -r` v4.10, root/Vector ok, sem Oops, e as duas fontes principais de spam sumiram.

### `2026-10-24` `service.sh` do companion carrega o `ath9k_htc` no boot e o `wmon` usa `wlan1` por padrão
Conferido no S20 com a v4.10 (uptime de 8 h 27 min, sem `usbwifi` à mão): `lsmod` mostra `ath9k_htc`/`ath9k_common`/`ath9k_hw`/`ath` carregados desde o boot, e o `wmon` sem argumentos procura o `wlan1` e, sem o dongle plugado, sai com rc=1 e uma mensagem, sem cair no `wlan0` interno.

### `2026-10-24` Flash com o Android ligado: `tools/flash-booted.sh`
O script refaz por `magiskboot`, sobre o boot atual, o que o AnyKernel faria no recovery: split do zImage, hexpatch `skip_initramfs`→`want_initramfs`, troca só do kernel (ramdisk, cmdline, dtb e kernel_dtb ficam os atuais), backup em `build/r8q/boot-<versão>-<data>.img`, gravação só se a partição não mudou desde o backup e md5 relido. Sem `--write` só prepara. Estreou na v4.11 (gravada à mão com os mesmos passos e conferida de novo pelo script em modo seco, mesmo md5 `49b07d8d…`). Substitui a ideia de rodar o AnyKernel com `TMPDIR` em `/data/local/tmp`.

### `2026-10-24` v4.11 gravada e bootada no S20 (`rear_torch_ua`)
Gravada com o Android ligado pelo `magiskboot` (md5 relido `49b07d8d…`; backup da v4.10 em `build/r8q/boot-v4.10-2026-10-24.img`) e reiniciada com a aprovação do usuário. Pós-boot: `/proc/version` v4.11, Magisk 30.7 com root e todos os módulos, `ath9k_htc` carregado pelo companion da v4.9, e os atributos `rear_torch_ua`/`rear_torch_max_s` presentes (=0). O reboot pelo `ssh` (`svc power reboot`) não faz nada; foi pelo `adb shell su -c 'svc power reboot'`.

### `2026-10-26` USB/IP como módulos no companion v4.11.1
`CONFIG_USBIP_CORE/VHCI_HCD/HOST=m` no `wirus_defconfig` e os três `.ko` (`usbip-core`, `vhci-hcd`, `usbip-host`) no companion v4.11.1, carregados pelo `service.sh` no boot (commit `2c8cea935`). Vermagic igual ao da v4.11; os CRCs foram provados pela Image recompilada com os `KBUILD_BUILD_*` da v4.11 (só 24 bytes diferentes, nenhum de código). Instalado no S20 pelo Magisk, reboot feito pelo usuário: os três módulos sobem no boot e o `vhci_hcd.0` existe.

### `2026-11-01` AR9271 (dongle) falha a init de HW no OTG do celular — provável energia — era falso contato do adaptador USB-C OTG
**Resolvido (2026-11-01, informado pelo usuário): a falha era falso contato do adaptador USB-C OTG, não energia nem driver.** Registro original: *alta* — (2026-08-16) — o driver `ath9k_htc` carrega (v4.8.2, VID:PID `0cf3:9271`) e o firmware transfere (`htc_9271-1.4.0.fw`, 51 KB, "Transferred FW"), mas a init do chip falha (`ath9k_htc: Failed to initialize the device` → `USB layer deinitialized`), então a `wlan1` **não sobe**. Celular descarregando ~587 mA no OTG durante o teste. Possível relação com o `OTG_ILIM` (a v4.3 subiu p/ 1500 mA, mas pode não bastar para o pico de init do AR9271) — cobre também o item "Validar o OTG em 1500 mA". **Fix a testar: hub OTG com energia externa** (ou replug/outra porta). ⚠️ O RTL8188SU (`0bda:8171`) tentado antes **não tem driver** nesta árvore (r8712u/rtl8192su não compilado, e nem faz monitor de verdade) — usar AR9271 (ath9k_htc) ou RTL8812AU (88XXau). Ver [[dongles-usb-suportados]]

### `2026-11-01` Dreno de standby — diagnostico FEITO e CORRIGIDO (2026-08-12)
*baixa* — o consumo de tela apagada e alto (**63% em 8h59m ≈ 7%/h**, contra 1-2%/h saudavel) e vem de duas fontes, ambas de userspace, nenhuma delas defeito: (1) **Mi Band** por BLE/GATT, mantida pelo app `com.mc.miband1` — `hal_bluetooth_lock` 14,86 h e `qup_uart` 14,98 h de 35,1 h = **~42% do uptime**; e o preco de usar a pulseira, decisao do usuario; (2) **NFC**, que enquanto **ligado** segura o wakelock **~98% do tempo** (47 min de wakelock nos 48 min em que ficou ligado apos o boot) — ja esta desligado desde 2026-08-11 13:18, e o certo e manter assim fora do pagamento por aproximacao. Sobra a deteccao de atividade do Google, que virou item proprio abaixo. **O AOD fica como esta — decisao do usuario em 2026-08-13**, apesar dos 1092 wakeups; nao levantar de novo. ⚠️ Duas conclusoes minhas anteriores estavam erradas e foram derrubadas pelo usuario — os detalhes e as licoes de metodo estao na memoria do projeto

### `2026-11-01` Usar dongle USB WiFi para monitor mode
**Validado em 2026-11-01:** com o adaptador OTG firme, o AR9271 inicializa (`wlan1`, Rev:1, FW 1.4); monitor + troca de canal pelo `iw` funcionam e o `tcpdump` captura com radiotap (canal 11: 1.244 frames em 5 s; 0 descartados), sem `overcurrent` no `dmesg`. A checagem do `service.sh` no boot virou item de validação. Registro original: *média* — infraestrutura pronta (2026-08-07): drivers `=m`, firmwares em `packaging/firmware`, helper `usbwifi` (casa VID:PID→módulo) e `depmod` no companion. Falta apenas: (1) ~~instalar o companion~~ **feito em 2026-08-08** (v4.3, já com o fix de `system/bin`); (2) ter o adaptador físico (AR9271/ath9k_htc recomendado, RTL8812AU tb); (3) ~~preparar helper de monitor+injection para o `wlan1`~~ **feito em 2026-08-13** (v4.8): o `wmon` no companion autodetecta a interface (prefere `wlan1`, cai no `wlan0` interno com canal fixo obrigatório), coloca em monitor e abre o `airodump-ng`, restaurando ao sair. Fluxo depois de plugar: `usbwifi` carrega o driver certo, depois `sudo wmon`. **Validação iniciada 2026-08-16** — dongle adquirido e `ath9k_htc` confirmado carregando; a falha de init era falso contato do adaptador USB-C OTG (2026-11-01, resolvido); falta conferir o boot do `service.sh` e validar o OTG em 1500 mA (item seguinte) (adicionado 2026-08-06, atualizado 2026-08-16)

### `2026-11-01` Validar o OTG em 1500 mA com dongle plugado
**Validado em 2026-11-01** com `tools/otg-tx-test.sh`: AR9271 na `wlan1`, num netns próprio, associado à `OpenWRT` (ArcherC5, canal 11), `iperf3` em upload por 60 s para a workstation: **55,2 Mbit/s, 395 MB, zero `overcurrent` no `dmesg`** e o OTG não caiu. Corrente da bateria durante o teste (tela ligada): mediana 765 mA, pico 1708 mA. Para isso, o `wpa-supplicant` 2.12 foi instalado no Termux (o `.deb` veio pela workstation, porque o DNS falha no `su` pelo ssh). Registro original: *média* — a v4.3 subiu o `OTG_ILIM` do max77705 de 900 para 1500 mA nos três pontos que escrevem o registrador. O teste é capturar em TX com o dongle e ver se some o `NOTIFY_EVENT_OVERCURRENT` do `dmesg` que derrubava o OTG. Depende do adaptador físico (mesmo bloqueio do item do monitor mode) (adicionado 2026-08-08)

### `2026-11-01` Conferir no próximo reboot se o `service.sh` carrega o `ath9k_htc`
Já estava validado (vários reboots desde a instalação do companion). No boot atual, `usbcore: registered new interface driver ath9k_htc` aos **11,5 s**, bem antes de o dongle ser plugado (probe aos 658 s): quem carrega é o `service.sh` do `nethunter_companion_r8q` (`usbwifi ath9k_htc`), não o hotplug. Com o dongle já plugado no boot, o registro do driver faz o probe do device existente, então a `wlan1` nasce sem replug.

### `2026-11-01` Decidir se o `AGE_STEP` fica em 0
**Já decidido (conferido em 2026-11-01):** o S20 roda em **`AGE_STEP=2` (float 4340 mV)**, meio-termo entre o degrau de fábrica (0, 4380 mV) e o dos ciclos (4, 4270 mV). Está gravado em `/data/adb/nethunter-battery.conf` (`AGE_STEP=2`, `FLOAT_VOLTAGE=4340`), que o `mod_companion` aplica no boot, e o sysfs do boot atual confere (`batt_age_step=2`, `batt_tune_float_voltage=4340`; `battery_cycle=1894`, `fg_asoc=90`). Registro original: *média* — (2026-08-10) — o mecanismo esta validado e funciona (ver DONE), mas foi **revertido para 4** ao fim do teste, que e onde a celula estava. Deixar em `0` sobe a float de 4270 para 4380 mV e devolve capacidade, ao custo de acelerar o desgaste de uma celula que ja tem ~1706 ciclos e esta no ultimo degrau de age forecast justamente por isso — e um trade-off capacidade x longevidade que so o usuario decide. Se ficar em 0, conferir que o `service.sh` do modulo de bateria reaplica no boot

### `2026-11-01` Validar os `dc_step_chg_*` (v4.12) no aparelho com carregador PPS de 25 W
Validado com o PPS plugado (carga direta, `batt_charging_source`=38, passo 0, ~4,8 A). `iout` `5290→4000` no passo 0: o `Ichg` do `sec_direct_chg_monitor` foi para 4000 mA na checagem seguinte e a corrente caiu em rampa até ~4,3 A. O `cond_iin[0]` acompanhou (`iout[1]/2` = 2000). Recusados com `-EINVAL`: iout < 2000, acima do DT, crescente ou com número errado de passos; `vfloat` acima do DT, < 4000 ou decrescente; `cond_vol` > `vfloat`; `cond_soc` decrescente; escrita no `cond_iin`. Trocar o `batt_age_step` (2→3→2) troca a linha (`vfloat` 4320/4340). O `cond_vol` do último passo fica em 4270, mas nunca é lido. Achado: voltar ao degrau 2 não sobe a float do carregador (ficou em 4320 até eu reescrevê-la com `batt_tune_float_voltage`), porque o `sec_bat_set_aging_step` só abaixa (anotado no #6). Restaurado: `iout` 5290/4090/3670 e float 4340. A troca natural de passo (4125/4250 mV, SOC 35/60) e o fim em 4340 seguem a lógica de stock; não foi esperado o carregamento até lá.

### `2026-11-01` Validar os `batt_siop_*` no aparelho
v4.12: os 10 atributos ecoam o DT. Teste com o PPS: SIOP destravado por ~2 min (`chmod 0644 siop_level`, `siop_level` 99). O `by_siop` caiu para `chgcurr(2000)` (~2,2 A); com `batt_siop_apdo_charging_limit_current`=1500 caiu para `chgcurr(1500)` (~1,2 A), na hora. Volta ao `siop_level` 100 → 5290 mA / ~4,3 A, e o lock 0444 e o APDO 2000 foram restaurados. Recusados com `-EINVAL`: APDO 500 e 7000, input 50, charging 6500, texto. A integração no `battctl`/app Mod ficou no #6.

### `2026-11-01` Integrar os `dc_step_chg_*` e os `batt_siop_*` no `battctl`/app Mod
Feito no projeto Mod por filha de fora (commits `4f70733` + `6986036`, mod_companion v17). No battctl entraram as chaves `DC_STEP_IOUT/VFLOAT/COND_VOL/COND_SOC` (listas `a,b,c`, validadas contra o DT e a float do degrau, com `cond_vol`×`vfloat` aplicado em 3 escritas) e os 10 `SIOP_*`, além de `set` com vários pares e `unset`. Depois de `AGE_STEP`/`BATTERY_CYCLE`, o battctl regrava a float do charger pelo `batt_tune_float_voltage`, só com cabo e fora do swelling. No app Mod, card "Carga rápida (25 W)" em Energia › Carga. Instalado no S20 sem reboot e testado só na leitura. A validação com escrita real (PPS, fora do swelling) ficou no TODO do Mod.

### `2026-11-02` Guardar o `Module.symvers` de cada release e ter um modo "só companion" no `build.sh`
(2026-10-26) No USB/IP v4.11.1 não havia `Module.symvers` salvo da v4.11; a prova dos CRCs foi recompilar com os `KBUILD_BUILD_*` da v4.11 e comparar a Image byte a byte. Salvar `Module.symvers` (e o `vmlinux`) em `build/r8q/<versão>/` a cada build. Além disso, o `build.sh` publica o zip do kernel junto com o companion: para um companion novo sobre a mesma Image, a raiz e o SD receberiam um zip de kernel com bytes diferentes do gravado (o deploy foi feito à mão). Uma flag `--companion-only` resolveria. (2026-11-01) Parcial: o `tools/repro-release.sh <versão>` reproduz uma release sem empacotar e salva `Module.symvers`/`vmlinux`/`.config` em `build/r8q/<versão>/` (feito para a v4.11, no nomount); falta o `build.sh` salvar isso a cada build e a flag só-companion. (2026-11-01) Feito, branch `build-fast`: o `build.sh` salva `Module.symvers`/`vmlinux`/`.config`/`linux_version.txt` em `build/r8q/<versão>/` a cada build, e o `build-nomount.sh` roda direto depois dele (avisa se o symvers salvo diverge do `out/`). O `repro-release.sh` passou a usar o ccache (sem `CCACHE_RECACHE`; `RECACHE=1` mantém o antigo), com a comparação da Image fatal fora do build-id e da data do qcacld (`tools/image-cmp-check.py`; ver `docs/nomount.md`). (2026-11-02) Feito, branch `companion-only`: `./build.sh --companion-only` roda o make e monta o companion, mas não refaz nem publica o zip do kernel e não toca `build/r8q/<versão>/`. Exige `MOD_VERSION=<versão>.N` (recusa antes do make) e o `Module.symvers` salvo da release (sem ele, manda rodar o `tools/repro-release.sh`); as linhas de `vmlinux` do `out/Module.symvers` têm de bater com o salvo, senão erro fatal. Publica só o companion (raiz, SD, `ZIP/` com `-$MOD_VERSION`), e a poda poupa o zip do kernel vigente. `KDIR`/`OUT` sobrescrevíveis para testar uma worktree contra o `out/` do checkout principal. Testado contra o `out/` da v4.12 com um v4.12.1 temporário: recusa com v4.12, erro sem symvers, erro com um CRC alterado no salvo, e com o salvo certo passou (14142 símbolos) e gerou só o companion (`version=v4.12.1`).

### `2026-11-02` Descobrir por que o `/proc/config.gz` do S20 serve o config stock
Causa: o `kernel/Makefile` da Samsung (desde o import do source G781BXXU1ATIG) gerava o `config_data.gz` a partir de `arch/arm64/configs/r8q_eur_openx_defconfig` fixo, em vez do `$(KCONFIG_CONFIG)` do upstream. Nada no device troca o arquivo. Corrigido para `$(KCONFIG_CONFIG)`; o `kernel/configs.o` regenerado tem `config_data.gz` idêntico ao `out/.config`. Vale a partir da próxima release do kernel (a v4.12 gravada continua servindo o stock).

### `2026-11-04` Validar a v4.15 (manager do KernelSU-Next coroado no boot)
Gravada no S20 e validada em 2026-11-04 pela sessão do S20FE_re (boot = Image da v4.15 + ramdisk stock, sem Magisk). Pronta desde 2026-11-03: kernel e companion v4.15 prontos em `build/r8q/`. Fix: o `track_throne()` busca o manager com os keyrings do processo e não cacheia base.apk que falhou ao abrir (patch `patches/kernelsu-next/0003-*`). Depois do flash (coordenado pela sessão do S20FE_re): dmesg do boot com `Crowning manager` na primeira busca (~35 s), sem `open … error` em massa; se sobrar algum, o errno do log diz a causa (`-126` = `ENOKEY`). Roteiro em [docs/kernelsu.md](docs/kernelsu.md#v415-o-manager-é-coroado-no-boot)

### `2026-11-16` Validar a v4.17 (zram lz4/zstd, zswap, kmsg terceira onda) no aparelho
Gravada com o OK do usuário e validada pela sessão do S20FE_re: `uname` v4.17, ksud 3.4.0, `nomount.ko` da v4.15 carregado com as regras (0 CRCs mudados), 26 módulos, `comp_algorithm` = `lzo [lzo-rle] lz4 lz4hc zstd`, zswap `enabled=N` com lzo/zbud. kmsg com ~25 min de uptime: as fontes rebaixadas caíram de ~727 para ~1 linha/min; o total (1439 → 1340/min) não compara, porque o antes era carregando e o depois teve câmera ligada. Tabela e o spam que sobrou em [docs/findings/2026-11-16-kmsg-v4.17.md](docs/findings/2026-11-16-kmsg-v4.17.md)

### `2026-11-26` Validar a v4.13 (KernelSU-Next) no aparelho: fases 1 e 2 (antigo #18)
Fases 1 e 2 já estavam OK em 2026-11-03; o que faltava (uso diário e root por app) ficou provado pelo uso: KSU-Next em uso contínuo da v4.13 à v4.21, com o `.allowlist` cheio (33.720 bytes).

### `2026-11-26` Validar a v4.14 (allowlist do KernelSU-Next persistindo) (antigo #20)
No boot da v4.21: `/data/adb/ksu/.allowlist` com 33.720 bytes, gravado em 2026-11-25 e preservado nos reboots seguintes; nenhum `-126` do KSU no dmesg (a única ocorrência é dado do touch).

### `2026-11-27` Gravar e validar a v4.22 (`vcell_now`)
Gravada e bootada com o companion v4.22; `vcell_now` fresco (varia entre leituras, contra o `voltage_now` em cache) e 0 linha de kmsg por leitura em `vcell_now`/`charge_type`/`dc_adc`. O `charge_type` em carga lenta não foi exercitado (o print é pr_debug no fonte).

### `2026-12-27` Confirmar o hit do ccache numa 1ª build de worktree (antigo #9)
Confirmado na build v4.27 da filha `pps-manual`, numa worktree nova (`.wt/Nethunter-Kernel-S20_FE_5G--pps-manual`): 92,0 % de hit (2580 hits, 225 misses; -j9; 3m05s), e a 1ª tentativa alcançou um erro de compilação em 1m56s — não os ~30 min de uma build fria. Os misses foram quase todos de `drivers/` por mudança no `sec_charging_common.h` (incluído em quase tudo), não cache frio. Confirma o cache-sharing worktree↔principal numa worktree nova (métricas reportadas pela filha; worktree já limpa no merge).
