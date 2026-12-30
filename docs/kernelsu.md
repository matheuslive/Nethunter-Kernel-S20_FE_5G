# KernelSU-Next no kernel próprio (v4.13)

A partir da v4.13, o kernel NetHunter 4.19.113 traz o **KernelSU-Next** builtin, para trocar o
root do S20 (SM-G780G, G780GXXSBEXG1, One UI 5.1) do Magisk para o KernelSU sem sair deste
kernel. Os kernels de terceiros do r8q com KernelSU (família not_kernel, 4.19.325) não bootam
neste firmware: devolvem `uname` falso (5.10.241) só ao root, e o netd e o netbpfload do
Android 13 discordam sobre o `inet_release`. E já foi descartado (DONE, 2026-08-07) subir esta árvore para o
4.19.325.

**Nada foi gravado no aparelho.** O flash e as duas fases abaixo são decisão do usuário.

## Por que o KernelSU-Next (decisão do usuário, 2026-11-03)

- É o fork com mais gente usando e mantendo (4,7 mil estrelas, release a cada poucas semanas) e
  mantém uma linha **non-GKI** de verdade, a branch `legacy`: a `dev` (v3.4.x) é só GKI 2.0/1.0,
  e a `legacy` recebe os backports para 3.4–5.4 (último commit em 2026-10-26).
- Hook **manual**: chamadas explícitas no fonte, verificáveis no build e sem patch de texto do
  kernel em runtime nem kprobes.
- O ReZygisk 1.0.0 reconhece o manager (`com.rifsxd.ksunext` está na lista dele) e a variante
  (ioctl `KSU_IOCTL_GET_HOOK_MODE`, específico do Next).
- **SUSFS fica para uma versão futura.** Ele mexe em structs do VFS (`struct inode`, `mount`
  etc.), o que muda o layout e os CRCs do MODVERSIONS e obriga a recompilar todos os `.ko`.

## Versão: driver 33294 = manager v3.4.0

| | |
|---|---|
| Submódulo | `KernelSU-Next/` → `github.com/KernelSU-Next/KernelSU-Next`, **tag `v3.4.0-legacy`** (`8af3d4fe`, 2026-09-25) |
| Driver | `KSU_VERSION` = 30000 + 3005 commits + 289 = **33294**, uapi **4** (o build imprime `-- KernelSU-Next version: 33294`) |
| Manager | **`KernelSU_Next_v3.4.0_33294-release.apk`** (release v3.4.0, 2026-09-21), pacote `com.rifsxd.ksunext`, versionCode 33294, uapi 4; md5 `c89d54e2959eecd5a2063bbd4da05bc7` |
| Assinatura | v2, cert de 0x3e6 B, SHA-256 `79e590113c4c4c0c222978e413a5faa801666957b1212a328e46c00c69821bf7`: é o par `KSU_NEXT_MANAGER_SIZE`/`HASH` que o driver aceita (conferido com `apksigner`) |

Por que a tag e não a ponta da `legacy`: é a única release non-GKI, e o par exato com o manager
importa, porque o `ksud` (que vem dentro do APK) confere a uapi (`ensure_uapi_version_matched`)
e pula os estágios se ela não bater. A ponta da `legacy` (`b933b1f7`, driver 33318) já está na
uapi **6**, à frente de qualquer manager publicado (o v3.4.2 é uapi 5).

### Patch local sobre a tag: deadlock do `pkg_observer` (decisão do usuário, 2026-11-03)

Na tag, o `track_throne()` roda **dentro** do callback do fsnotify em `/data/system`, ainda sob o
`down_write()` que o rename pegou no `i_rwsem` do diretório. Abrir o `packages.list` com o
dcache frio pega o mesmo rwsem: o processo trava no próprio lock segurando o
`throne_tracker_mutex`, e installd/system_server enfileiram atrás (travamento ao instalar ou
atualizar app). O upstream corrigiu isso depois da tag, em `d652a89d` + `a56b9199`.

`patches/kernelsu-next/0001-pkg_observer-defer-track_throne.patch` porta só a parte do
`kernel/manager/pkg_observer.c`: o `track_throne()` vai para `task_work` (roda antes de a
syscall voltar ao userspace, fora do lock), e o evento só conta com `FS_CREATE|FS_MOVED_TO`.
Antes, todo open/close do `packages.list` disparava um rescan de `/data/app`. Ficam de fora a
vigia de `/data/adb` (depende do `cd739c78`) e os outros arquivos do `a56b9199` (sulog,
event_queue, apk_sign, throne_tracker), que são correções independentes. O arquivo resultante
é idêntico ao `pkg_observer.c` da ponta da `legacy`, exceto pela vigia de `/data/adb`
(conferido com `diff`). Não mexe em uapi nem em versão.

Como é aplicado: o `tools/ksu-patches.sh` aplica `patches/kernelsu-next/*.patch` no working
tree do submódulo, de forma idempotente (aplicado é pulado; patch que não aplica nem reverte é
fatal). O `build.sh` e o `tools/repro-release.sh` o chamam antes do `make`. O repro roda antes o
`tools/ksu-reset.sh`: se o working tree não for exatamente commit + patches da árvore (sobra de
patch de outra versão), guarda o diff em `build/r8q/ksu-reset-<data>.patch` e o zera. O commit do
submódulo continua o da tag, então a versão (`rev-list --count` + 289) segue **33294**, e o
`git status` do kernel mostra o submódulo com "modified content": é esperado. O hook LSM
`inode_rename` continua chamando o `track_throne()` direto, como na ponta da `legacy` (só depois
do boot e só quando o `system` renomeia o `packages.list`).

### v4.14: fix da persistência do allowlist

**Sintoma na v4.13:** o root concedido por app (`ksud profile set` ou o manager) funciona na
hora, mas some no reboot: o `/data/adb/ksu/.allowlist` fica com 0 bytes, e o dmesg mostra
`KernelSU: save_allow_list create file failed: -126` (`-EKEYREVOKED`). Diagnóstico e o
contorno por módulo (`ksugrants`) no `docs/firmware/kernelsu/ALLOWLIST-NAO-PERSISTE.md` do
S20FE_re.

**Causa (lida no código, não medida em runtime):**
- O `do_persistent_allow_list()` (`kernel/policy/allowlist.c`) roda em `task_work` no init
  (pid 1), mas antes do `filp_open()` faz `override_creds(ksu_cred)`.
- A `ksu_cred` é um `prepare_creds()` do `kernelsu_init()` (`core/init.c`). Esse initcall roda
  no `kernel_init`, antes do `/init` existir, e a cópia sai sem session keyring.
- O `/data` é f2fs com fscrypt **v1**, e as chaves ficam no keyring legado `"fscrypt"`, no
  session keyring que o init cria depois e que todo o userspace herda (vold, zygote, ksud).
- Abrir ou criar arquivo em `/data/adb/ksu` (diretório cifrado) com o inode frio chama
  `setup_file_encryption_key()` (`fs/crypto/keysetup.c`). A chave não está no keyring do
  filesystem (`s_master_keys`), então o código cai no fallback v1,
  `fscrypt_setup_v1_file_key_via_subscribed_keyrings()` → `request_key(logon,
  "fscrypt:<desc>")`, que procura **nos keyrings da cred corrente**. O `-126` só pode vir
  daí: a busca no keyring do filesystem (`search_fscrypt_keyring`) troca `-EKEYREVOKED` por
  `-ENOKEY`.
- Com a `ksu_cred`, essa busca só alcança o session keyring de usuário do root, onde o que
  existe com esse nome está revogado. Daí o `-EKEYREVOKED` (o `keyring_search_iterator`
  devolve isso quando só acha a chave revogada).
- O `ksud` grava no mesmo diretório porque herda o session keyring do init. A leitura do boot
  (`ksu_load_allow_list()`) não faz override e roda com a cred de quem a chama.
- O workaround do upstream para isso (`init_session_keyring`, `CONFIG_KSU_ALLOWLIST_WORKAROUND`,
  hook `key_permission`) é **código morto** na tag: o keyring do init é capturado, mas nada o
  instala (o `ksu_filp_open_compat` da tag é só um `filp_open`).

**Fix:** `patches/kernelsu-next/0002-allowlist-save-with-init-keyrings.patch`, aplicado pelo
`tools/ksu-patches.sh` como o 0001:
- A gravação usa uma cred nova, `ksu_prepare_save_cred()`: um `prepare_creds()` feito no
  próprio `task_work`, ou seja, uma cópia da cred do init, **com os keyrings do init**.
- Dessa cópia, só a identidade e o domínio vêm da `ksu_cred`: uids/gids, `securebits`, os cinco
  conjuntos de capabilities e o estado SELinux inteiro (`task_security_struct`, pelo helper
  novo `ksu_cred_copy_selinux()` em `selinux/selinux.c`). Para o SELinux, a gravação continua
  sendo feita pelo domínio `u:r:ksu:s0`, como antes.
- A cred é descartada ao fim (o `override_creds()` tem a própria referência, e o
  `revert_creds()` a solta). Se o `prepare_creds()` falhar, a gravação volta à `ksu_cred`, com
  um `pr_warn`.
- Os outros usos da `ksu_cred` (`throne_tracker`, `kernel_umount`, `su_mount_ns`,
  `file_wrapper`, `ksud_integration`) ficam como estão: não gravam em diretório cifrado com
  inode frio.

Driver, uapi e ABI não mudam (ver "Checagens do build da v4.14").

**O que esperar no aparelho:**
- Na v4.14, todo `ksud profile set` (ou grant pelo manager) imprime no dmesg uma linha `save
  allow list, name: <pkg> uid :<uid>, allow: 1` por app, no lugar do `save_allow_list create
  file failed: -126`.
- `ls -l /data/adb/ksu/.allowlist` deve dar mais de 0 bytes: 8 de cabeçalho (magic `0x7f4b5355`
  + versão) mais um `struct app_profile` por entrada.
- Depois de um reboot, o manager mostra os apps com root sem o `ksugrants`, e o boot imprime
  `allowlist version: 4` em vez de `allowlist file invalid`.
- Se ainda aparecer `-126`, a hipótese do keyring do init está errada.
- Se aparecer `-13` (`EACCES`), é o SELinux. Nesse caso, conferir no `/proc/keys` (como root)
  em qual keyring está a chave `logon fscrypt:…`.
- O módulo `ksugrants` pode continuar instalado: o que ele faz é idempotente.

#### Checagens do build da v4.14

O build é de 2026-11-03, às 19:58, feito na worktree `ksu-allowlist-fix` com `-j8` (havia
10,8 GB livres). O banner é `Linux version 4.19.113-NetHunter_matheuslive_r8q_v4.14 … #1 SMP
PREEMPT`.

- **Kbuild:** driver `33294`, tag `v3.4.0-legacy`, nenhum warning no `drivers/kernelsu/`.
- **Patch na Image:** a string `save_allow_list: prepare_creds failed, using ksu_cred` está no
  `zImage` do zip. No `vmlinux` aparece o símbolo `ksu_cred_copy_selinux` (o
  `ksu_prepare_save_cred` é `static` e foi inlinado).
- **CRCs** (`tools/symvers-crc-check.sh build/r8q/v4.13/Module.symvers
  build/r8q/v4.14/Module.symvers`): **14143 iguais, 0 novos, 0 divergentes/ausentes**. Os `.ko`
  da v4.13 carregam na v4.14.
- **nomount.ko da v4.14** (`KDIR=<worktree> tools/build-nomount.sh v4.14`): 60 de 60 CRCs, em
  `build/r8q/v4.14/nomount/` (md5 do `.ko`: `6b20ea174fb62355f15212eb4cef12f3`).

| Entregável (em `build/r8q/` do checkout principal) | md5 |
|---|---|
| `NetHunter_matheuslive_r8q_v4.14.zip` | `c479f6a6f2ea84a94d02e1fbcd64fa45` |
| `nethunter-companion-r8q-v4.14.zip` (`version=v4.14`/`4140`) | `fe5c5f17089e22a90aeb1c0a4b00c5a2` |
| `v4.14/` (`Module.symvers`, `vmlinux`, `.config`, `nomount/`) | |

**Nada foi gravado no aparelho nem copiado para o SD:** o build rodou com
`SD_HOST=nohost.invalid`. O companion foi salvo com a versão no nome, e o
`nethunter-companion-r8q.zip` da v4.13 segue intacto em `build/r8q/`. Os nomes no SD e em
`ZIP/` ficam a cargo de quem gravar.

### v4.15: o manager é coroado no boot

**Sintoma na v4.14:** o manager nunca é reconhecido no boot. Na busca dos ~35 s, o dmesg mostra
`KernelSU: open /data/app/…/base.apk error.` para praticamente todos os base.apk, e nenhum
`Crowning manager`. Mais tarde (depois do unlock) a maioria já abre, mas o base.apk do manager
não é testado de novo.

**Causas (lidas no código):**
- O `track_throne()` (`kernel/manager/throne_tracker.c`) faz `override_creds(ksu_cred)` antes
  de abrir o `packages.list` e cada base.apk. É a mesma classe do bug do `.allowlist` (v4.14):
  a `ksu_cred` não tem o session keyring do init, e abrir um base.apk cujo inode ainda está
  frio (nenhum outro processo o abriu) cai no fallback v1 do fscrypt e falha. Os já abertos
  por alguém têm o `i_crypt_info` e passam, por isso o quadro melhora com o tempo.
- A falha "gruda": `is_manager_apk()` devolvia `false` no erro de abertura, e o `my_actor()`
  guardava o hash do caminho no `apk_path_hash_list`. As buscas seguintes pulam o caminho
  enquanto ele existir.

**Fix:** `patches/kernelsu-next/0003-throne-tracker-current-keyrings-no-sticky-open-failure.patch`,
aplicado pelo `tools/ksu-patches.sh` depois do 0001 e do 0002:
- O `track_throne()` usa `ksu_prepare_throne_cred()`: `prepare_creds()` do processo atual (os
  chamadores rodam em contexto de processo: `task_work` do `pkg_observer`, hook LSM do
  `renameat` no `system_server`, `ksud`), com uids, caps, `securebits` e o SELinux da
  `ksu_cred`, como o `ksu_prepare_save_cred()` do 0002. Em kthread, ou se o `prepare_creds()`
  falhar, volta à `ksu_cred`. O helper é uma cópia do do 0002, e não um helper movido: mexer
  nas linhas do 0002 quebraria a checagem reversa do `ksu-patches.sh` (o "já aplicado").
- `is_manager_apk()` devolve `1` (manager), `0` (não é) ou o errno da abertura. No erro, o
  caminho **não** entra no cache, e a próxima busca tenta o base.apk de novo. Nome de pacote
  diferente e assinatura inválida continuam no cache (são definitivos).
- O log vira `open <path> error: <errno>` (ratelimited, porque um caminho com erro é retentado
  a cada busca).

Driver, uapi e ABI não mudam.

**O que esperar no aparelho:**
- Na primeira busca (~35 s): `Found new base.apk at path: …, is_manager: 1` e `Crowning
  manager`, sem `open … error` em massa.
- O errno no log discrimina a causa: se ainda houver `open … error: -126` (`ENOKEY`) ou
  `-128` (`EKEYREVOKED`), a hipótese dos keyrings está errada (ou incompleta); outro errno aponta
  outra causa. Atenção: `-126` é `ENOKEY`, não `EKEYREVOKED` (`-128`); a seção da v4.14 acima
  rotula o `-126` como `EKEYREVOKED`.
- O contorno por `post-fs-data.d` (supercall que fixa o uid do manager) fica redundante.

#### Checagens do build da v4.15

O build é de 2026-11-03, às 23:23, feito na worktree `ksu-throne-cred` com `-j8` (havia
12,7 GB livres). O banner é `Linux version 4.19.113-NetHunter_matheuslive_r8q_v4.15 … #1 SMP
PREEMPT`.

- **Kbuild:** driver `33294`, os três patches aplicados (o `ksu-patches.sh` roda duas vezes
  seguidas sem erro: "aplicado" e depois "ja aplicado"), nenhum warning no `drivers/kernelsu/`.
- **Patch na Image:** a string `open %s error: %ld` está no `vmlinux`, e a antiga
  `open %s error.` sumiu.
- **CRCs** (`tools/symvers-crc-check.sh build/r8q/v4.14/Module.symvers
  build/r8q/v4.15/Module.symvers`): **14143 iguais, 0 novos, 0 divergentes/ausentes**.
- **nomount.ko da v4.15** (`KDIR=<worktree> tools/build-nomount.sh v4.15`): 60 de 60 CRCs,
  vermagic `…_v4.15`, em `build/r8q/v4.15/nomount/` (md5 do `.ko`:
  `55823f06f5d3b45ca880af9d3a96c4e6`).

| Entregável (em `build/r8q/` do checkout principal) | md5 |
|---|---|
| `NetHunter_matheuslive_r8q_v4.15.zip` | `8c6179c3c08194980c19789cd8919420` |
| `nethunter-companion-r8q-v4.15.zip` (`version=v4.15`/`4150`) | `90106d91417a3ae336f31dfb88fe5a0e` |
| `v4.15/` (`Module.symvers`, `vmlinux`, `.config`, `nomount/`) | |

**Nada foi gravado no aparelho nem copiado para o SD** (`SD_HOST=nohost.invalid`), como na v4.14.

Outros commits da `legacy` depois da tag, para um bump futuro (quando sair a próxima release
`-legacy` com manager):
- `0550f9eb`: quatro defeitos de mutação de policy do SELinux; `465490a2`: dormir com o
  `policy_rwlock` de escrita.
- `7eac8a17`/`cd739c78`: no caminho de syscall, `su` cai em `sh` enquanto não houver `ksud`.
  Não afeta o hook manual deste kernel (o caminho manual só reescreve para o ksud depois de
  conferir o allowlist, que na fase 1 está vazio).

## Integração

Submódulo + symlink `drivers/kernelsu` → `../KernelSU-Next/kernel`, `obj-$(CONFIG_KSU)` em
`drivers/Makefile` e `source "drivers/kernelsu/Kconfig"` em `drivers/Kconfig`. Antes de buildar
num clone novo: `git submodule update --init KernelSU-Next`. O clone tem de ser **completo**: a
versão sai de `git rev-list --count` (um clone raso daria outro número; em caso de dúvida,
`KSU_VERSION_OVERRIDE=33294` no make).

Config (fim do `wirus_defconfig`; conferir sempre no `out/.config`): `CONFIG_KSU=y`,
`CONFIG_KSU_MANUAL_HOOK=y` (precisa ser explícito: com `KPROBES=y` o default seria o modo
kprobes, que o Kconfig diz não servir abaixo do 5.10), `KSU_DEBUG`, `DISABLE_MANAGER`,
`DISABLE_POLICY` e `ALLOWLIST_WORKAROUND` desligados.

### Hooks manuais

| Arquivo | Função | Chamada |
|---|---|---|
| `fs/exec.c` | `do_execveat_common` | `ksu_handle_execveat` enquanto `ksu_execveat_hook` (ksud/init), depois `ksu_handle_execveat_sucompat` (cobre execve, execveat e o compat de 32 bits) |
| `fs/open.c` | `do_faccessat` | `ksu_handle_faccessat` |
| `fs/stat.c` | `vfs_statx` | `ksu_handle_stat` |
| `fs/stat.c` | `newfstat` | `ksu_handle_newfstat_ret` (corrige o `st_size` do init.rc que o init lê) |
| `fs/read_write.c` | `ksys_read` | `ksu_handle_sys_read` enquanto `ksu_vfs_read_hook` (injeção do rc do ksud) |
| `drivers/input/input.c` | `input_handle_event` | `ksu_handle_input_handle_event` enquanto `ksu_input_hook` (safe mode: volume− 3× no boot) |
| `kernel/reboot.c` | `reboot` | `ksu_handle_sys_reboot` (supercall: entrega o fd do driver; não reinicia nada) |

`task_fix_setuid`, `inode_rename` (rastreio do manager pelo `packages.list`) e `inode_permission`
vão pelo LSM (`security_add_hooks` no `__init`). devpts não tem hook nesta versão (a chamada
está comentada no próprio driver).

### O Kbuild do KSU-Next reescreve o fonte do kernel: aqui não

O `kernel/Kbuild` da tag aplica `sed -i` no fonte do kernel **durante o build**, quando não acha
certas funções. Com `-j`, isso rodaria em paralelo com a compilação dos mesmos arquivos. Por
isso as condições já estão satisfeitas no fonte (a árvore fica limpa depois do build: conferido
no `git status`):
- `fs/namespace.c`/`fs/internal.h`: `can_umount()`/`path_umount()` do 5.9 (umount de módulos
  por app), escritos à mão no lugar do sed, com o ramo `CONFIG_KDP_NS` da Samsung.
- `include/linux/seccomp.h`: `atomic_t filter_count` (o KSU zera ao tirar o seccomp do processo
  com root). Fica nos **4 bytes de padding** entre `int mode` e `filter` (o `sizeof` continua 16
  no arm64, e o `_Static_assert` no `kernel/seccomp.c` garante isso) e **fora do genksyms**
  (`#ifndef __GENKSYMS__`). Assim nem o layout do `task_struct` nem os CRCs mudam. O sed do
  upstream poria o campo no mesmo lugar, mas mudaria o CRC de tudo o que alcança o
  `task_struct`.
- `lib/string.c`/`include/linux/string.h`: `strscpy_pad()` do 5.2 (`458a3bf82df4`). O
  `kernel_compat.h` do KSU-Next supõe que todo kernel ≥ 4.14.222 o tem (backport das LTS), e o
  4.19.113 da Samsung não tem. É um símbolo exportado novo, e não muda nenhum CRC.
- `security/selinux/include/objsec.h`: acessores `selinux_inode()`/`selinux_cred()` (do 5.1),
  que só devolvem o ponteiro. `hooks.c`, `selinuxfs.c` e `xfrm.c` ficaram **intocados**, exceto
  por um comentário que contém as strings procuradas pelo Kbuild. Sem ele, o sed reescreveria
  dezenas de acessos no SELinux da Samsung.

Checagens de Samsung do driver: `SAMSUNG_UH_DRIVER_EXIST` é definido (o `kernel/cred.c` cita
`CONFIG_KDP_CRED`), e o `#error` dele só dispara com `CONFIG_UH`/`KDP`/`RKP`, que estão todos
desligados aqui (como `DEFEX`). `SECURITY_SELINUX_ALWAYS_ENFORCE=y` não atrapalha: o KSU muda a
policy, não o modo.

## ABI dos `.ko`

Com `MODVERSIONS=y`, o `same_magic()` do `kernel/module.c` ignora a primeira palavra do vermagic
(a release `4.19.113-…_v4.13`): o que decide se um `.ko` carrega são os **CRCs**. A v4.13 não
muda nenhum CRC de símbolo da v4.12; o resultado do join está em [Checagens do build](#checagens-do-build).

- **Companion** (`nethunter_companion_r8q`, 36 `.ko`): o `build.sh` o recompila junto
  (v4.13). O da v4.12 também carregaria, pelos CRCs, mas sai junto por consistência.
- **nomount.ko** (`tools/build-nomount.sh v4.13`, [docs/nomount.md](nomount.md)): os CRCs
  também carregam, mas quem compara `uname -r` com o vermagic do `.ko` antes do `insmod` tem de
  receber o `.ko` da v4.13 (gerado; ver Checagens).

## Plano de migração em duas fases

A mecânica: o AnyKernel troca só a Image e preserva o ramdisk (o Magisk
continua lá), e o *Complete Uninstall* do Magisk restaura o boot de backup dele, **com o kernel
antigo**. Por isso o kernel é regravado depois da desinstalação.

### Fase 1: v4.13 com o Magisk intacto, sem manager

1. Backup do boot atual (v4.12 + Magisk): o `tools/flash-booted.sh` faz isso sozinho, ou pelo
   recovery. Rollback = gravar o `NetHunter_matheuslive_r8q_v4.12.zip` (em `ZIP/` no S20) ou o
   backup.
2. Gravar o `NetHunter_matheuslive_r8q_v4.13.zip` e o `nethunter-companion-r8q-v4.13.zip`.
3. **Não instalar o manager nem nenhum metamódulo.** Sem `/data/adb/ksud`, o KSU não dá root a
   ninguém, mas **não fica inerte**: no second stage do init ele aplica as regras dele na policy
   (por cima da que o magiskinit já patchou), injeta no init.rc as linhas `exec … /data/adb/ksud
   post-fs-data|services|boot-completed` (que falham por arquivo ausente) e mantém os hooks e o
   LSM ativos. É essa convivência que a fase 1 testa. O sucompat não intercepta nada: o
   allowlist está vazio, e o root do Magisk (domínio `magisk`) não é o domínio do KSU (`ksu`).
4. Conferir:
   - `uname -r` = `4.19.113-NetHunter_matheuslive_r8q_v4.13`; `sys.boot_completed=1`.
   - `dmesg | grep -i kernelsu`: o banner e `KernelSU-Next: Hook mode: Manual` no log do build.
   - Magisk e módulos como antes: `magisk -c`, a lista de módulos, Zygisk/ReZygisk. O
     `rezygiskd` deve logar **"Magisk root implementation found"**, não "Multiple": ele acha o
     KSU pelo `reboot()`, mas sem `/data/adb/ksu/bin/ksud` o descarta.
   - Companion: `lsmod` com ath9k_htc e usbip.
5. Rollback se não bootar: recovery → zip da v4.12 (ou o backup do boot). Vale o mesmo roteiro de
   diagnóstico de bootloop de agosto (`/proc/last_kmsg` sobrevive ao reboot neste kernel).

### Fase 2: trocar o root

6. Antes: salvar a lista de apps com root e a DenyList (`magisk.db` não migra). Ex.: como root, `magisk --sqlite "SELECT * FROM policies"` e `magisk --denylist ls` para
   arquivo.
7. Magisk app → Desinstalar → **Desinstalação completa**. Reboot (volta o kernel do backup do
   Magisk). ⚠️ Ele só restaura o boot se achar `/data/magisk_backup_<sha1>` casando com a imagem
   que patchou, e depois de vários reflashes por AnyKernel/`tools/flash-booted.sh` isso pode não
   existir mais: conferir `ls /data/magisk_backup_*` antes. Alternativa sem passar por um kernel
   antigo: montar com o `magiskboot` um boot = ramdisk stock (do firmware G780GXXSBEXG1) + Image
   da v4.13 e gravá-lo direto (mesmo padrão do `flash-booted.sh`), e depois tirar o
   `/data/adb/magisk*` e o app do Magisk.
8. Recovery → `NetHunter_matheuslive_r8q_v4.13.zip` de novo, agora sobre um ramdisk sem Magisk.
   Reboot.
9. Instalar o `KernelSU_Next_v3.4.0_33294-release.apk` (deve mostrar "Funcionando", versão
   33294, modo de hook manual). Não usar outro manager: o driver só aceita a assinatura acima.
10. Instalar o **metamódulo** pelo manager e reiniciar (abaixo). Antes disso, nenhum módulo
    monta: no KSU-Next 3.4 o `ksud` **não monta nada sozinho**. A montagem é só o
    `metamount.sh` do metamódulo, que roda depois dos `post-fs-data.sh` dos módulos.
11. Reconfigurar: root por app pelo manager e a antiga DenyList como App Profile "umount
    modules" por app.

### Metamódulo

O KSU-Next v3.4.0 **precisa de metamódulo** para montar os módulos: o `ksud` não monta nada
sozinho, e a montagem é só o `metamount.sh` do metamódulo, que roda depois dos
`post-fs-data.sh` dos módulos.

- **Recomendado: o nomount upstream v2.2.0** (`github.com/maxsteeel/nomount`, `module/`), que
  já é um metamódulo do KSU (`metamodule=true`, `metamount.sh`, `metainstall.sh`) e carrega o
  `.ko` por `ksud insmod`. O `customize.sh` dele procura `nomount-android*-4.19.ko` pelo nome de
  GKI, que este kernel não tem, então o `.ko` da v4.13 entra já como `lkm/nomount.ko`. Um
  nomount adaptado ao Magisk (`insmod` no post-fs-data + `skip_mount` para o magic mount pular)
  perde o sentido sob o KSU, porque não há magic mount.
- Fallback: `meta-overlayfs` (o metamódulo oficial; `CONFIG_OVERLAY_FS=y` está aqui).
- Para depois: nomount builtin (`CONFIG_NOMOUNT=y`), que dispensa o `insmod`.

## Módulos públicos que mudam de comportamento sob o KernelSU-Next

| Módulo | Sob KernelSU-Next |
|---|---|
| ReZygisk v1.0.0 | **ok.** `which magisk` só escolhe o caminho; acha o KSU pelo fd do `reboot()` e reconhece `com.rifsxd.ksunext` e a variante Next. O `sepolicy.rule` já traz as regras para o domínio `ksu`. Módulos Zygisk seguem por ele |
| zygisk-detach | **degrada:** o `magisk --denylist` do `post-fs-data.sh` falha (sem efeito colateral); o resto funciona |
| PlayIntegrityFix | **revisar:** usa `/data/adb/magisk/util_functions`, `/data/adb/magisk/busybox` e `magisk --denylist`; o `resetprop` vem do ksud. Atualizar para a versão do PIF que suporta KSU |
| nomount (upstream) | vira o **metamódulo** (acima) |

Regras gerais para os demais:
- `post-fs-data.d/`, `post-mount.d/` e `service.d/` em `/data/adb` rodam igual no KSU
  (`exec_common_scripts`).
- O `ksud` cria `/data/adb/ksu/bin/resetprop` (link para ele mesmo) e põe `/data/adb/ksu/bin`
  no PATH dos scripts de módulo; o busybox é `/data/adb/ksu/bin/busybox`.
- O domínio SELinux do root é **`ksu`** (`u:r:ksu:s0`), não `magisk` nem `su`: regra de
  `sepolicy.rule` ou `ksud sepolicy patch` que cite `magisk` precisa da variante `ksu`.
- `.replace` não existe (nenhum módulo daqui usava). Módulo não instala pelo recovery, só pelo
  manager ou por `ksud module install`.
- O `ksud` **pula os estágios** se ainda achar o Magisk (`utils::has_magisk()`). Daí a ordem
  da fase 2: nunca instalar o manager com o Magisk no ramdisk.
- O `overlay.d/` do companion (rc do gadget HID, experimental) não é processado sem
  magiskinit.

## Checagens do build

Build de 2026-11-03 (`-j6`, `Linux version 4.19.113-NetHunter_matheuslive_r8q_v4.13 … #1 SMP
PREEMPT`, 2º build às 17:02 com o patch do `pkg_observer`), sem nenhum warning no `drivers/kernelsu/` (o
`gcc-wrapper.py` os torna fatais):

- **Config** (`out/.config`): `CONFIG_KSU=y`, `CONFIG_KSU_MANUAL_HOOK=y`, os outros quatro
  desligados. O log do Kbuild: `KernelSU-Next version: 33294`, `tag: v3.4.0-legacy`, `Hook
  mode: Manual`, assinatura do manager `0x3e6`/`79e59011…`.
- **Fonte intacto depois do build:** o `git diff` é o mesmo de antes (fora a correção do
  `strscpy_pad`). Nenhum `sed` do Kbuild rodou.
- **Image** (`zImage` do zip): banner com a v4.13, strings do driver (315 com `KernelSU`), a
  tag `v3.4.0-legacy` e o rc injetado (`exec u:r:ksu:s0 root -- /data/adb/ksud post-fs-data`,
  `services`, `boot-completed`). No `vmlinux`: `kernelsu_init`, os sete `ksu_handle_*` dos
  hooks, `path_umount` e `strscpy_pad`.
- **Patch na Image:** as strings novas `defer track_throne: alloc failed` e `task_work_add
  failed` estão no `zImage`; o `Module.symvers` é idêntico ao do build sem o patch.
- **CRCs** (`tools/symvers-crc-check.sh build/r8q/v4.12/Module.symvers
  build/r8q/v4.13/Module.symvers`): **14142 iguais, 0 divergentes/ausentes, 1 novo**
  (`strscpy_pad`). O `module_layout` é o mesmo `0x185d1607` desde a v4.11. O vermagic dos
  `.ko` só difere na release (`…_v4.12` × `…_v4.13`), e isso o MODVERSIONS ignora. Os `.ko`
  da v4.12 carregariam na v4.13.
- **nomount.ko da v4.13** (`KDIR=<worktree> tools/build-nomount.sh v4.13`): 60 de 60 CRCs, em
  `build/r8q/v4.13/nomount/` (o "(605)" no `modinfo` é a contagem de commits do clone novo; o
  commit é o mesmo `bf1847f`).

A Image da v4.13 foi compilada na worktree `kernelsu`, não no checkout principal. Por isso
`tools/repro-release.sh v4.13` rodado do checkout principal **não** reproduz byte a byte: os
caminhos entram via `__FILE__`, e o `image-cmp-check.py` acusa a diferença. Não é preciso:
`Module.symvers`, `vmlinux` e `.config` já estão salvos em `build/r8q/v4.13/`.

### Entregáveis

| Arquivo | md5 | Onde |
|---|---|---|
| `NetHunter_matheuslive_r8q_v4.13.zip` (22 MB) | `0ba019e5bbf3f56098c3e917382cda9d` | `build/r8q/`, raiz do SD (substitui o v4.12, que fica em `ZIP/`), `/sdcard/ZIP/`, `<SD>/ZIP/` |
| `nethunter-companion-r8q.zip` (v4.13) | `344eb7993d571d419edd7132aac57c73` | `build/r8q/`, raiz do SD; `nethunter-companion-r8q-v4.13.zip` nas duas `ZIP/` |
| `KernelSU_Next_v3.4.0_33294-release.apk` | `c89d54e2959eecd5a2063bbd4da05bc7` | as duas `ZIP/` (não instalado) |
| `nomount.ko` + `nm` da v4.13 | `build/r8q/v4.13/nomount/md5.txt` | só na workstation |

Rollback: `NetHunter_matheuslive_r8q_v4.12.zip` e `nethunter-companion-r8q-v4.12.zip` nas
duas `ZIP/`, mais os backups `boot-`, `dtbo-` e `vbmeta-nethunter-v4.12-20261103.img`
(gravados lá em 2026-11-03, 14:59).
