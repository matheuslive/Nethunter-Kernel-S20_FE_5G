# Bateria do r8q pelo sysfs — o que o kernel NetHunter expõe

O módulo Magisk que aplica estes ajustes no boot (`battctl`,
`/data/adb/nethunter-battery.conf`) vive no **mod_companion do app Mod** desde
2026-10-08; a cópia legada que ficava em `packaging/magisk-battery/` foi
removida em 2026-11-01. Aqui fica a parte do kernel: o que cada
atributo de `/sys/class/power_supply/battery/` faz, o que exige o kernel
NetHunter e as armadilhas do driver `sec_battery`. As correntes do SIOP
estão em [siop-sysfs.md](siop-sysfs.md).

## Por que via sysfs e não pelo device tree

Todos os números de carga do r8q vivem no device tree
(`arch/arm64/boot/dts/samsung/r8q/kona-sec-r8q-*-overlay-r*.dts`:
`battery,charging_current`, `battery,chg_float_voltage`, thresholds térmicos,
degraus do step charging). O boot image v2 deste device usa a **seção dtb
stock**, e o AnyKernel não substitui essa seção — ou seja, editar `.dts` no
kernel não chega ao aparelho. O que resta como superfície de controle é o
sysfs, e é nele que este módulo trabalha.

## O que exige o kernel NetHunter

| Parâmetro | Kernel stock | NetHunter r8q v4.3+ |
|---|---|---|
| `FULL_CAPACITY` (limite de carga) | ✅ | ✅ |
| slate mode, store mode | ✅ | ✅ |
| `SIOP_LEVEL` + `SIOP_LOCK`, `WC_*`, `SKIP_SWELLING`, `SAFETY_TIMER`, `WDT_KICK_DISABLE`, `BATTERY_CYCLE` | ✅ | ✅ |
| `FLOAT_VOLTAGE`, correntes, corrente de corte, limites térmicos, `WPC_TEMP_*` | ❌ | ✅ |
| `AGE_STEP` (exige **v4.5+**) | ❌ | ✅ |
| `dc_step_chg_*`, carga rápida de 25 W, e `batt_siop_*` (v4.12+) | ❌ | ✅ |
| `dc_adc`, retrato do ADC do direct charger (v4.21+) | ❌ | ✅ |
| `vcell_now`, VCELL fresco do fuel gauge em µV (v4.22+) | ❌ | ✅ |
| `batt_pps_manual` e `batt_pd_list`, PPS manual pelo buck (v4.27+) | ❌ | ✅ |

### SIOP e o `siop.sh` absorvido

`SIOP_LEVEL` é o throttle global de corrente: o framework o baixa com a tela
ligada ou o aparelho quente. `SIOP_LOCK=1` deixa o atributo em `0444` depois de
aplicar, e aí nem o framework nem o root escrevem nele (o `battctl` destranca
sozinho quando você manda um valor novo). Isso substitui o
`/data/adb/service.d/siop.sh`, que o instalador **importa e desativa**
(renomeia para `siop.sh.absorvido-pelo-modulo`) — manter os dois faria os dois
brigarem no boot. O `service.sh` do módulo roda depois do `sys.boot_completed`,
o que fecha melhor a janela em que o framework poderia escrever primeiro.

Travar o SIOP em 100 tira o principal freio térmico da carga; o que sobra para
conter calor é `CHG_TEMP_HIGH`/`CHG_TEMP_REC` + `CHG_LIMIT_CURRENT`.

### `BATTERY_CYCLE` não é cosmético

Define o degrau de *age forecast*, e com ele a float voltage e o "cheio". No
r8q os degraus são 0/300/400/700/1000 ciclos → 4380/4360/4340/4320/4270 mV.
Baixar o número devolve a tensão de célula nova, desfazendo a proteção que o
kernel aplica a uma velha. Depois de escrever, o `battctl` dispara
`battery_cycle_test`, que é quem chama o `sec_bat_aging_check()` — sem isso o
degrau só seria recalculado no próximo boot.

### `AGE_STEP` é o caminho direto (v4.5+)

O `BATTERY_CYCLE` chega no mesmo lugar **mentindo a contagem de ciclos**, que
também alimenta o `sec_bat_check_battery_health()` — você perde a leitura real
do desgaste junto. O `AGE_STEP` fixa o degrau sem tocar no contador: escreve em
`batt_age_step`, que chama o `sec_bat_set_aging_step()` direto, pulando o
recálculo por ciclos. `0` = célula nova (4380 mV no r8q), `4` = o último degrau.

Vale para o pacote inteiro — float, `swelling_normal_float_voltage`, tensão de
recarga e condição de cheio —, ao contrário do `FLOAT_VOLTAGE`, que só empurra
`VOLTAGE_MAX` ao charger e é desfeito por qualquer swelling/step charging.

É o único atributo deste sysfs que **recusa com `-EINVAL`** um valor inválido
em vez de aceitar e ignorar em silêncio; nele o código de retorno do write vale.
Se os dois estiverem no arquivo de configuração, o `AGE_STEP` é aplicado depois
do `BATTERY_CYCLE` e vence.

⚠️ A proteção existe por um motivo: numa célula com ~1700 ciclos, fixar o
degrau 0 é carregar a 4380 mV justamente o que já está gasto.

Os `batt_tune_*` só são criados com `CONFIG_ENG_BATTERY_CONCEPT=y`, habilitado
no `wirus_defconfig` a partir da v4.3. Sem eles o módulo instala e funciona,
apenas com o conjunto reduzido — o `customize.sh` avisa qual dos dois casos é o
seu.

### Carga rápida de 25 W: `dc_step_chg_*` (kernel v4.12+)

O *direct charging* (carregador PPS, cabo APDO) carrega em 3 passos que só
existiam no device tree. A partir da v4.12 o kernel os expõe em
`/sys/class/power_supply/battery/`. Cada atributo gravável lê e aceita
**uma lista com um inteiro por passo** (3 no r8q). `iout`, `vfloat` e
`cond_soc` têm uma linha por degrau de age e o atributo mexe só na do degrau
atual; `cond_vol` é uma tabela só, para todos os degraus (o aging apenas a
recorta para baixo):

| Atributo | O que é | No aparelho (degrau 2) |
|---|---|---|
| `dc_step_chg_val_iout` | corrente de saída de cada passo (mA) | `5290 4090 3670` |
| `dc_step_chg_val_vfloat` | float de cada passo (mV) | `4125 4250 4340`* |
| `dc_step_chg_cond_vol` | tensão que passa ao próximo passo (mV) | `4125 4250 4270`** |
| `dc_step_chg_cond_soc` | SOC que passa ao próximo passo (%) | `35 60 100` |
| `dc_step_chg_cond_iin` | só leitura: corrente de entrada da troca (mA) | `2045 1835 0` |
| `dc_step_chg_info` | só leitura: tipo, passo atual, valores e os do DT | — |

\* O DT diz 4380 no último passo; o age forecast já o recorta para a float do
degrau (4340 no degrau 2). \*\* O último valor das condições não é limiar de
nada (não há passo depois); o 4270 é sobra de um recorte do degrau 4 no boot.

```sh
B=/sys/class/power_supply/battery
cat $B/dc_step_chg_info
echo "4000 3500 3000" > $B/dc_step_chg_val_iout   # carga rápida mais fria
```

Regras (o `write` devolve **`-EINVAL`** e não grava nada se um valor falhar;
`-ENODEV` se o DT não trouxe a tabela):

- **nunca acima da fábrica**: o teto é a cópia do DT tirada no boot, e
  `vfloat`/`cond_vol` também não passam da float do degrau;
- `iout` ≥ 2000 mA (o mínimo do direct charger) e não crescente entre passos;
  gravar `iout` recalcula o `cond_iin` (`iout[i+1] / 2`, a conta do próprio
  driver);
- `vfloat` ≥ 4000 mV e não decrescente; `cond_vol` e `cond_soc` não
  decrescentes;
- `cond_vol[i]` ≤ `vfloat[i]` nos passos que trocam por tensão (senão o passo
  nunca alcança a condição e trava ali): **para baixar os dois, grave
  `cond_vol` primeiro; para subir, `vfloat` primeiro**.

Com o carregador PPS plugado, a escrita vale **na hora** (o driver reescolhe
o passo pelo mesmo caminho da troca de degrau de age); sem ele, no próximo
plug. Os valores são da linha do degrau atual: escreva **depois** do
`AGE_STEP`, porque trocar o degrau passa a usar a linha do novo degrau (com os
valores de fábrica dela, recortados pela float). Nada persiste no reboot.

A releitura ecoa exatamente o que foi gravado. Validado no aparelho em
2026-11-01 com PPS de 25 W (o `Ichg` muda na checagem seguinte do driver).

### ADC do direct charger: `dc_adc` (kernel v4.21+)

Só leitura (`0444`, sem `store`). Uma linha, campos sempre nesta ordem
(contrato com o app Mod; não muda sem combinar com ele):

```
vin=<mV> iin=<mA> vbat=<mV> vout=<mV> ichg=<mA> dietemp=<0,1 °C> ichg_set=<mA> iin_set=<mA> vfloat=<mV> active=<0|1>
```

| Campo | O que é |
|---|---|
| `vin` | tensão de entrada do PCA9468 (VBUS do PPS), 16 mV/LSB |
| `iin` | corrente de entrada, 4,89 mA/LSB com a compensação de ganho do chip (`adc_comp_gain`) e piso 0 |
| `vbat` | tensão da bateria medida pelo PCA9468, 5 mV/LSB |
| `vout` | tensão de saída do charge pump, 5 mV/LSB |
| `ichg` | **não mede nada no r8q**: o driver Samsung deixa o canal IOUT (CH4) desligado no `ADC_CFG` (só CH7/6/5/3/2/1), e o registrador devolve um valor fixo (39 mA no aparelho, v4.21). Corrente na bateria: `current_now`. Campo mantido pelo contrato |
| `dietemp` | temperatura do die em décimos de °C: `(935 − raw) × 0,435 °C`, limitada a −250…1600 como o driver (−25…160 °C) |
| `ichg_set` | último ICHG programado pelo driver (`pdata->ichg_cfg`) |
| `iin_set` | último IIN programado pelo driver (`pdata->iin_cfg`); o registrador `IIN_CFG` fica um degrau (100 mA) acima por design do `pca9468_set_input_current()` |
| `vfloat` | última V_FLOAT programada pelo driver (`pdata->v_float`) |
| `active` | `1` = direct charging em curso e chip em ACTIVE (ADC válido) |

```sh
cat /sys/class/power_supply/battery/dc_adc
# medido no S20 (v4.21, 2026-11-26), carregando por DC:
vin=7936 iin=1220 vbat=3930 vout=3940 ichg=39 dietemp=613 ichg_set=6000 iin_set=2645 vfloat=4125 active=1
# sem PPS (formato; ADC 0, setpoints = último programado):
vin=0 iin=0 vbat=0 vout=0 ichg=0 dietemp=0 ichg_set=6000 iin_set=2000 vfloat=4340 active=0
```
(o `vbat` é a tensão vista pelo PCA9468 e pode divergir do `voltage_now` do fuel gauge: 3930 contra 4073 mV na mesma leitura.)

As conversões são as do `pca9468_read_adc()` (`drivers/battery_v2/pca9468_charger.c`),
os mesmos pares de registradores, máscaras e passos. A diferença é a leitura:
**uma transação i2c só** (`STS_B`…`STS_ADC_8`, 11 bytes) sob o `i2c_lock` do
driver, então os campos são do mesmo instante. A ponte é a
`pca9468_get_dc_adc()` (`include/sec_dc_adc.h`), chamada pelo `show` do
`sec_battery`.

Garantias:

- **nunca devolve erro e nunca imprime no kmsg**: sem direct charging, com o
  chip em standby, com falha de i2c ou sem o PCA9468 (driver ausente ou que
  não fez probe), os campos de ADC saem 0 e `active=0`; os setpoints são o
  estado do driver (0 se não há chip);
- **não perturba a carga**: não escreve em registrador nenhum, não toca no
  `adc_val[]` (o cache que a lógica de carga usa) nem no estado do driver, e
  não toma o `pca9468->lock` (que fica preso por até centenas de ms nas
  mensagens PPS); só o `i2c_lock`, pelo tempo de uma transação;
- `active=1` exige as duas coisas: o estado do driver fora de `NO_CHARGING` e
  o bit `ACTIVE_STATE` do `STS_B`. Nos estados de preparação (`CHECK_VBAT`,
  `PRESET_DC`) o chip ainda está em standby e o nó dá `active=0`.

**Não há período mínimo de leitura.** O `ADC_CTRL` fica em `AUTO_MODE` (o
driver nunca o muda no r8q; o `FORCE_NORMAL` só vem com
`CONFIG_DUAL_BATTERY_CELL_SENSING`, desligado, ou do `dchg_adc_mode_ctrl`), e
nesse modo o chip converte sozinho, continuamente, enquanto está em ACTIVE:
ninguém dispara conversão nem espera o `ADC_DONE` (a interrupção fica
mascarada) e o próprio driver lê os `STS_ADC` a qualquer momento no loop de
carga. Ler mais rápido que o ciclo de conversão do chip (não documentado no
fonte) só repete o valor. O custo por leitura é uma transação i2c de 11 bytes;
a 4 Hz isso é desprezível perto do loop do driver.

### Tensão da célula fresca: `vcell_now` (kernel v4.22+)

Só leitura (`0444`, sem `store`). Uma linha: inteiro em **µV** + `\n`
(contrato com o app Mod; não muda sem combinar com ele).

```sh
cat /sys/class/power_supply/battery/vcell_now
4073281   (formato: µV, sem casas decimais)
```

- **Fresca a cada leitura**: lê o registrador `VCELL` (0x1A) do MAX77705 na
  hora, uma transação i2c. O `voltage_now` (em µV também) é o valor que o
  monitor do `sec_battery` guardou no último ciclo e só é truncado a mV;
  o `vcell_now` é o instante da leitura.
- **Escala do `max77705_fg_read_vcell()`** (78,125 µV/LSB), mas sem truncar a
  mV: `µV = raw × 625 / 8` (truncado no µV; `raw × 78125` estouraria u32 acima
  de ~3,4 V). Entre leituras o valor anda em degraus de 78 µV.
- **Nada no kmsg**, nem em falha: a leitura não passa pelo
  `max77705_bulk_read()` (que imprime a cada retry); é tentativa única sob o
  mesmo `i2c_lock` do MFD. Não mexe no `voltage_now`, no contador de print do
  fuel gauge nem no `vempty_mode` (o `max77705_fg_read_vcell()` mexe nos dois).
- **Erro**: falha de i2c → o `read()` falha com `EIO`; sem fuel gauge MAX77705
  (impossível no r8q) → `ENODEV`. Não há valor sentinela na linha.
- Ponte: `max77705_fg_get_vcell_uv()` (`include/sec_vcell_now.h`, stub com
  `-ENODEV` se o driver não é built-in), chamada pelo `show` do `sec_battery`.

O custo é uma transação i2c de 2 bytes por leitura. O `VCELL` é atualizado
pelo próprio chip no ciclo de conversão dele (não documentado no fonte); ler
mais rápido que isso só repete o valor.

### PPS manual pelo buck: `batt_pps_manual` e `batt_pd_list` (kernel v4.27+)

Para testar carregadores (tela "Charger test" do app Mod). Contrato com o app;
não muda sem combinar com ele.

**`batt_pd_list`** (só leitura, `0444`): uma linha por PDO da lista que o
`make_pd_list()` monta no attach, sem kmsg. Sem cabo PD, vazio.

```
idx pdo_pos FIXED|APDO minmV maxmV maxmA sel
0 1 FIXED 5000 5000 3000 0
1 2 FIXED 9000 9000 2770 0
2 4 APDO 3300 11000 3000 1
```

- `idx` = posição na lista do `sec_battery`; `pdo_pos` = posição no Source
  Capabilities (1-based, a do `select_pdo`); FIXED tem `minmV = maxmV`.
- `maxmA` dos FIXED já vem cortado pelo `sec_battery` (potência máxima de PD e
  `max_input_current`); o dos APDO é o anunciado pela fonte.
- `sel = 1` no PDO em vigor (`current_pdo_num` do último PS_RDY).
- A lista só tem o 5 V, **um** FIXED (o de maior tensão que cabe na potência)
  e todos os APDO: não é o Source Capabilities inteiro.

**`batt_pps_manual`** (`0664`): escrita `"mV mA [icl]"` liga, `"0"` desliga. O
`icl` existe a partir da **v4.29**.

```sh
echo "9000 2000" > /sys/class/power_supply/battery/batt_pps_manual
cat /sys/class/power_supply/battery/batt_pps_manual
4 9000 2000   (pdo_pos mV mA; "0" se desligado)
echo "9000 1000 500" > /sys/class/power_supply/battery/batt_pps_manual   # v4.29+
cat /sys/class/power_supply/battery/batt_pps_manual
4 9000 1000 500   (4º campo só quando icl != mA)
echo 0 > /sys/class/power_supply/battery/batt_pps_manual
```

- **Sempre pelo buck (MAX77705), nunca pelo charge pump**: com o PPS fixado à
  mão e o PCA9468 (2:1) ligado a corrente na bateria fica sem controle. Ligado,
  o mux fica em SWITCHING (flag próprio, não o `test_mode_source`).
- Escolhe o primeiro APDO do `batt_pd_list` que contém a tensão e aguenta a
  corrente. Passo de **20 mV** e **50 mA** (unidades do request PPS),
  `mV <= 11000`.
- **`icl`** (v4.29+, opcional): pede `mA` à fonte e limita a entrada do celular
  (input current limit do MAX77705) a `icl`. Passo de 50 mA,
  `100 <= icl <= mA` (abaixo de 100 o driver grava `0x00` no registrador). Sem
  ele, `icl = mA`, como antes. Reescrever o nó já ligado, mudando só o `icl`,
  aplica o valor novo na hora. O registrador vai até 3200 mA: acima disso o
  driver satura nele, e o nó segue mostrando o valor pedido. O registrador tem
  passo de 25 mA e piso nominal de 100 mA (`0x00`-`0x03`). **Com `icl` 100 a
  entrada medida passou do limite**: 156-221 mA a ~9,2 V (medido pelo Mod,
  2026-12-30). O fonte não explica (tolerância do chip, ADC ou registrador com
  outro valor; não isolado); em 300, 500 e 800 a leitura bate.
- **Leitura**: o 4º campo só aparece quando `icl != mA`; com os dois iguais a
  linha tem os 3 campos de sempre (compatível com o app que exige 3).
- **Lixo depois dos campos** (`"9000 1000 500 x"`, `"9000 1000 abc"`): `EINVAL`
  a partir da v4.29; espaço e `\n` no fim são aceitos. Num primeiro campo `0`
  o resto é ignorado e desliga, como sempre.
- **Detectar o suporte ao `icl`**: na v4.27/v4.28 o `store` lia só dois números
  e **ignorava em silêncio** o 3º campo (o write dá certo, sem `EINVAL`, e o
  buck fica em `mA`). O write não serve de teste, portanto: escrever com
  `icl < mA` e **reler**; 4 campos = suportado, 3 campos = kernel antigo, com a
  entrada limitada só pelo `mA`. Sem cabo, usar a versão do `uname -r`
  (`..._v4.29` ou maior).
- O **input current** do buck segue o `icl` (re-afirmado a cada 10 s e em
  todo pedido do `sec_battery`, para a lógica térmica/step não sobrescrever).
  A corrente de carga da bateria **não** é mexida: é o `batt_max_charge_current`.
- **Keepalive**: o kernel re-pede o PPS a cada 10 s (a spec manda o sink
  repetir em < 15 s) e segura o wakelock `sec-direct-pps-manual` enquanto
  ligado.
- **Desliga sozinho**: detach, saída do PDIC_APDO, 5V-only (`HV_DISABLE`, que
  tem precedência), PowerShare (`wc_tx`), health de proteção (overheat,
  overheatlimit, cold, overvoltage) ou falha no request. O app deve reler o nó.
- Ao desligar (`"0"`): volta ao PDO fixo e o mux decide de novo (direct
  charging/PPS automático se couber), como num attach.
- **AICL**: se o VBUS afundar até o limite do buck (~4,6 V: cabo ruim ou PPS
  pedido abaixo disso), o MAX77705 baixa o limite sozinho, de 100 em 100 mA,
  até o piso de 300; o keepalive repõe o `icl` em até 10 s. Com `icl <= 300`
  ele não reduz.
- **Falso "cheio" com `icl` baixo**: o `sec_battery` dá carga completa quando a
  corrente na bateria fica entre 0 e 655 mA com a célula acima do
  `full_condition_vcell` (4330 mV na célula nova, 4220 no último degrau de age).
  Com a entrada estrangulada isso acontece antes da hora: o SOC é reescalado
  para 100 % e a carga pode parar. O PPS manual continua ligado. Testar com a
  célula abaixo dessa tensão.
- **Safety timer**: conta pela potência do carregador, não pelo `icl`; uma carga
  longa e lenta com a tela apagada pode expirar (`health` = *Safety timer
  expire*, carga parada). O PPS manual não cai por isso.
- **Erros da escrita**: `EINVAL` valor fora do passo/limite, lixo no fim
  (v4.29+) ou nenhum APDO que contenha a tensão com essa corrente; `ENODEV` sem
  cabo PDIC_APDO; `EBUSY` com 5V-only, PowerShare ou health de proteção.
- Ponte: o `store` valida contra o `pd_list` e repassa ao `sec-direct-charger`
  por `POWER_SUPPLY_EXT_PROP_DIRECT_PPS_MANUAL` (valor empacotado,
  `SEC_PPS_MANUAL_PACK`); a lógica de PD fica toda no `sec_direct_charger.c`.

### Potência do fuel gauge: `batt_fg_power` (kernel v4.28+)

Só leitura (`0444`, sem `store`). Uma linha, campos sempre nesta ordem, separados
por espaço (contrato com o app Mod; não muda sem combinar com ele):

```
isys_mA isysavg_mA vsys_mV iin_mA vbyp_mV
```

```sh
cat /sys/class/power_supply/battery/batt_fg_power
420 461 4280 665 9162   (formato; números do "[FG power]" do kmsg)
```

| Campo | Registrador do MAX77705 | Escala (a mesma do driver) | O que é |
|---|---|---|---|
| `isys_mA` | `ISYS` (0x43) | `raw × 312,5 µA`, truncado a mA | corrente instantânea do nó SYS (o consumo do sistema, fora a carga da bateria) |
| `isysavg_mA` | `AvgISYS` (0x4B) | idem | a mesma, média do chip |
| `vsys_mV` | `VSYS` (0xB1) | 0,15625 mV/LSB (conta em 2 partes do `max77705_fg_read_vsys()`) | tensão do nó SYS |
| `iin_mA` | `IIN` (0xD0) | `raw × 0,125 mA`, truncado a mA | corrente de entrada no CHGIN do MAX77705 (o caminho do buck) |
| `vbyp_mV` | `VBYP` (0xB3) | 0,427246 mV/LSB (conta em 2 partes do `max77705_fg_read_vbyp()`) | tensão do nó BYP (atrás do FET de entrada do CHGIN) |

Os cinco são registradores **sem sinal** no driver: nenhum campo fica negativo
e o sentido do fluxo não sai daqui (ver PowerShare abaixo). O `ISYS` só leva a
compensação de `fuelgauge,fg_resistor` quando ela é diferente de 2; no r8q o
dts dá `<0x2>` (5 mΩ), então os valores são o registrador cru escalado, como
no `[FG power]`.

Garantias:

- **Fresca a cada leitura**: lê os 5 registradores na hora, não o cache da
  última linha do kmsg nem nada que o monitor do `sec_battery` guardou. Uma
  transação i2c de 2 bytes por registrador, as 5 numa seção só sob o
  `i2c_lock` do MFD (o monitor e o charger não intercalam no meio; os campos
  são de um intervalo de menos de 1 ms, não de um instante atômico do chip).
- **Nada no kmsg**, nem em falha: não passa pelo `max77705_bulk_read()` (que
  imprime a cada retry), tentativa única por registrador. Não mexe no
  `info.pr_cnt` (o contador de print que os `max77705_fg_read_*()` usam) nem em
  estado nenhum do fuel gauge.
- **Erro**: falha de i2c em qualquer dos 5 → o `read()` falha com `EIO`; sem
  fuel gauge MAX77705 (impossível no r8q) → `ENODEV`. Não há valor sentinela
  na linha nem linha parcial.
- Ponte: `max77705_fg_get_power()` (`drivers/battery_v2/include/sec_fg_power.h`,
  stub com `-ENODEV` se o driver não é built-in), chamada pelo `show` do
  `sec_battery`; mesmo ponteiro do fuel gauge publicado no probe que o
  `vcell_now` usa.

**Sem cache, de propósito**, como `vcell_now` e `dc_adc`: são 5 transações de 2
bytes (menos de 1 ms de barramento a 400 kHz), e o `i2c_lock` fica preso só esse
tempo. A ~1 Hz enquanto a tela está aberta isso é ruído perto do que o próprio
monitor do `sec_battery` faz a cada ciclo (`[FG power]`, `get_battery_info`, os
`batt_current_ua_*`), que lê esses mesmos registradores com retry. Ler mais
rápido que o ciclo de conversão do chip (não documentado no fonte) só repete
o valor.

#### Qual fonte vale em cada modo

O consumo do sistema (`isys`/`vsys`) é do MAX77705 no buck e sem cabo, mas **não
em direct charging**: ali o `ISYS` lê 0 e o consumo só sai por estimativa (ver
"Consumo do sistema em direct charging"). A **entrada** também muda de chip. Do fonte (`sec_direct_charger.c`, `sec_battery_sysfs.c`,
`max77705_charger.c`):

| Modo | Como identificar | Entrada (V × I) | `iin`/`vbyp` do `batt_fg_power` |
|---|---|---|---|
| Sem cabo | `status` = Discharging, sem cabo | não há | **`iin`/`vbyp` ficam RESIDUAIS, não ~0** (medido no aparelho, v4.28, 2026-12-27: o registrador do chip segura o último valor — visto `iin=298 mA`/`vbyp=9266 mV`, o 9 V do PPS anterior; o próprio `[FG power]` do kmsg mostra o mesmo). O app **deve descartá-los sem cabo** (gate por `online`/`status`). `isys`/`vsys` seguem válidos (o sistema drena da bateria) |
| Buck: HV fixo 9 V, 5 V, AFC, PPS manual (v4.27) | `dc_adc` com `active=0` | **`vbyp × iin` do `batt_fg_power`** | **são a entrada real**: o PCA9468 está off e toda a corrente passa pelo CHGIN do MAX77705 |
| Direct charging (25 W, PCA9468 2:1) | `dc_adc` com `active=1` (ou `direct_charging_chg_status`) | **`vin × iin` do `dc_adc`** | **não são a entrada**: o `sec_direct_chg_set_charging_source()` põe o MAX77705 em `SEC_BAT_CHG_MODE_BUCK_OFF` ao ir para DIRECT; a energia entra pelo PCA9468 direto na bateria. Medido no aparelho (v4.28, 2026-12-27): **`iin`/`vbyp` ficam RESIDUAIS** (298 mA/9266 mV, os mesmos de sem cabo, com o `dc_adc` em ~8640 mV/~1000 mA) e **`isys` lê 0** (`isysavg` decai até 0). Nenhuma corrente do `batt_fg_power` vale neste modo |
| PowerShare / OTG (`wc_tx`, UNO) | `wc_tx` = 1 / cabo OTG | não há entrada; energia **sai** | em PowerShare o MAX77705 vira boost reverso (UNO) e o `vbyp` é a saída dele, ajustada por `VBYPSET` (`max77705_set_uno_vout()`); o `iin` não tem sinal e o fonte não diz se ele mede a corrente saindo (a conferir no aparelho). Corrente da bateria: `current_now` (negativa, mA) |

Duas armadilhas:

- **`direct_charging_status` não diz o modo**: ele lê `now_isApdo` (o PDO em
  vigor é um APDO), não o charge pump. Em PPS manual dá 1 com o PCA9468 off.
  O charge pump ligado se vê pelo `dc_adc active=1`.
- **O próprio `batt_current_ua_now` da Samsung erra o PPS manual**: ele escolhe
  a fonte pelo tipo de cabo (`is_pd_apdo_wire_type` → lê o PCA9468; senão o
  `VBYP`/`IIN` do fuel gauge), e em PPS manual o cabo é APDO com o PCA9468
  off. A regra certa é a da tabela: `dc_adc active`.

Balanço para a tela (mV × mA = µW; o `current_now` do `battery` é em mA,
em µA é o `batt_current_ua_now`):

```
P_entrada = vbyp × iin            (buck)   |  vin × iin do dc_adc  (DC)
P_sistema = vsys × isys
P_bateria = vcell × I_bat          (vcell_now ÷ 1000, current_now; > 0 carregando)
perda     = P_entrada − P_sistema − P_bateria
```

`P_sistema = vsys × isys` não vale em direct charging.

#### Consumo do sistema em direct charging

Não há registrador que o meça: o `ISYS` lê 0 e o canal IOUT do PCA9468 está
desligado (`ichg` fixo em 39). O driver **estima** por balanço, no
`get_system_current()` do `pca9468_charger.c` (sai no kmsg como
`get_system_current: isys=NmA`, a cada ~10 s):

```
isys_mA ≈ 2 × (iin − 11,52) − current_now     (iin do dc_adc; dc_adc active=1)
P_sistema ≈ vout × isys                       (vout do dc_adc)
```

O 11,52 mA é o `iin_fsw_cfg[3]` (`switching-frequency = <0x3>` no dts r8q). O 2×
é o charge pump 2:1 ideal: as perdas dele entram como se fossem consumo do sistema.

É a diferença de dois números grandes lidos em instantes diferentes, então é
ruidosa: no S20, o kmsg deu 118–890 mA em 8 linhas, e 8 pares seguidos de
`dc_adc`/`current_now` deram 126–264 mA, fora um de 826 na transição. Usar só com
média (≥ 10 s), descartar negativo e rotular como estimativa. Com ela, a `perda`
do balanço deixa de ser independente: não calcular em direct charging.

### Leitura sem kmsg (v4.21)

Ler estes nós não imprime mais nada no kmsg (os erros de verdade, como falha
de i2c, continuam saindo), conferido no fonte da v4.21: `charging_type`,
`hv_charger_status`, `vbyp_voltage`, `direct_charging_chg_status`,
`error_cause`, `cc_info`, `batt_full_capacity`, `pd_disable`,
`wc_tx_stop_capacity`, `fg_cycle`, `fg_asoc`, `fg_full_voltage`, `mode`,
`online`, `batt_current_ua_now`, `batt_current_ua_avg`, `dchg_temp` e o
`dc_adc`. A maior parte já estava muda desde a limpeza de 2026-10-24
(`fd873d231`) e as ondas de kmsg da v4.17–v4.18. A v4.21 calou o resto:

- `mode`: a `MULTI_CHARGER_MODE` não tem suporte em nenhum charger do r8q, e a
  falha esperada imprimia 2 linhas de erro (no `sec-direct-charger` e no
  `show`). Agora o repasse é quieto (`psy_do_property_quiet`), e o valor
  continua `master`;
- `vbyp_voltage` e `batt_current_ua_now` (carregando sem direct charging): o
  `VBYP(...)` e o `isys_current=...` do fuel gauge, que saíam numa a cada ~10
  leituras de tensão, viraram `pr_debug`. O monitor não perde nada: o
  `[FG power]` do ciclo dele já traz ISYS e VBYP, e o health do max77705
  imprime a VBYP que pede.

Na v4.22: `charge_type` com o `slow_charging` ligado imprimia
`slow-charging mode` a cada leitura; virou `pr_debug` (o valor não muda). O
`vcell_now`, novo, nasce mudo.

Na v4.28: o `batt_fg_power`, novo, nasce mudo (leitura própria, sem o
`max77705_bulk_read()` e sem os `pr_info` dos `max77705_fg_read_*()`).

A medição por nó é a do `kmsg-node-cost.sh` (`~/Android/S20FE_re/scripts/`).

## Armadilhas conhecidas

- **Subir o degrau de age com o cabo plugado não sobe a float do carregador.**
  O `sec_bat_set_aging_step()` só repassa a float nova ao charger se ela for
  **menor** que a atual. Indo do degrau 3 (4320 mV) para o 2 (4340 mV) com o
  PPS plugado, o carregador ficou em 4320 até o próximo plug (o primeiro
  número do `fg_full_voltage` mostra o valor do charger). No boot isso não
  aparece, porque o plug reaplica a float. Corrigir na hora gravando a float
  do degrau em `batt_tune_float_voltage` (visto 2026-11-01).
- **`INPUT_CURRENT`/`FAST_CURRENT` desligam o step charging.** Escrever nesses
  atributos liga as flags `test_max_current`/`test_charge_current` do driver, e
  `sec_step_charging.c` passa a retornar cedo. A carga vira corrente constante
  até a float voltage, sem os degraus da Samsung. É modo de engenharia; use
  consciente.
- **O framework disputa `batt_full_capacity`.** É o mesmo atributo que o
  "Proteger bateria" da One UI usa. Quem escreve por último vence — daí o
  `BOOT_DELAY_SEC` (aplica depois do boot completar) e o `WATCHDOG_SEC`
  opcional, que devolve o seu valor se alguém o mudar.
- **`STORE_MODE` é one-way.** O handler do driver só trata valor diferente de
  zero; não há caminho de desligamento. Para sair, comente a chave e reinicie.
- **Float voltage, correntes e temperaturas não voltam sozinhas.** `reset`
  desfaz limite de carga e slate mode; o resto só retorna ao padrão do device
  tree depois de um reboot (com as chaves comentadas no arquivo, senão o
  `service.sh` reaplica).
- **Temperaturas são em décimos de grau**: `500` = 50,0 °C.
- **O `write` nesses atributos "falha" mesmo funcionando.**
  `sec_bat_store_attrs()` começa com `ret = -EINVAL` e nenhum handler
  `batt_tune_*` faz `ret = count` — só `batt_full_capacity`, `store_mode` e
  `batt_slate_mode` fazem. O valor é aplicado e o `write(2)` devolve erro assim
  mesmo, então um `echo ... > batt_tune_fast_charge_current` na mão sempre
  reclama. O `battctl` decide pela releitura, não pelo código de retorno.
- **`FLOAT_VOLTAGE` não pode ser conferido pela leitura.** O `store` repassa o
  valor ao charger (`POWER_SUPPLY_PROP_VOLTAGE_MAX`), mas o `show` lê
  `battery->pdata->chg_float_voltage`, que continua com o número do device
  tree. O `status` sinaliza isso na linha; para confirmar o valor real, veja o
  `dmesg` do charger. Medido: `set FLOAT_VOLTAGE 4200` → leitura segue 4270.
