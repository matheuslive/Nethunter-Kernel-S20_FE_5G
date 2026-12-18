#!/bin/bash
# Grava o kernel de um zip AnyKernel no S20 com o Android LIGADO (sem recovery),
# pelo magiskboot (binario avulso no aparelho; ver MB abaixo), sobre a imagem de
# boot atual:
#   - backup do boot atual (fica no aparelho e em build/r8q/boot-<atual>-<data>-<md5>.img;
#     o md5 curto da particao no nome evita que dois flashes do mesmo dia se sobrescrevam);
#   - split do zImage (Image.gz-dtb) do zip, hexpatch skip_initramfs -> want_initramfs
#     (faz o kernel usar o ramdisk da particao boot, stock ou Magisk; validado na
#     v4.15 com ramdisk stock);
#   - troca so o kernel; ramdisk, cmdline, dtb e kernel_dtb ficam os do boot atual;
#   - grava so se a particao nao mudou desde o backup e confere o md5 relendo-a;
#   - com --write, instala TAMBEM o companion da mesma versao (ksud module
#     install; regra do usuario de 2026-12-18) -- ver bloco no fim do arquivo.
# Nao reinicia o aparelho. Gravar so com aprovacao explicita do usuario.
#
# Uso: tools/flash-booted.sh <zip> [--write]
#   sem --write: so prepara e confere a imagem nova (nada e gravado).
#   NO_COMPANION=1: grava so o kernel, sem o companion.
#   COMPANION=<zip local>: usa esse companion em vez do versionado do SD.
#
# MB: caminho do magiskboot NO APARELHO. Sem MB no ambiente, usa o primeiro que
# existir entre /data/adb/tools/magiskboot, /data/adb/ksu/bin/magiskboot e
# /data/adb/magisk/magiskboot (este so existe com o Magisk instalado).
set -euo pipefail

ZIP=${1:?uso: $0 <zip> [--write]}
WRITE=${2:-}
HOST=${S20_HOST:-root@s20}
MB=${MB:-}
DIR=$(cd "$(dirname "$0")/.." && pwd)
WD=/data/local/tmp/flash-booted
LOCAL=$DIR/tmp/flash-booted
STAMP=$(date +%F)

mkdir -p "$LOCAL"
unzip -o -q "$ZIP" zImage -d "$LOCAL"
ssh "$HOST" "rm -rf $WD; mkdir -p $WD"
scp -q "$LOCAL/zImage" "$HOST:$WD/"

ssh "$HOST" 'sh -s' <<EOF
set -e
cd $WD
MB='$MB'
if [ -z "\$MB" ]; then
	for c in /data/adb/tools/magiskboot /data/adb/ksu/bin/magiskboot \
		/data/adb/magisk/magiskboot; do
		[ -x "\$c" ] && { MB=\$c; break; }
	done
fi
[ -n "\$MB" ] && [ -x "\$MB" ] || {
	echo "magiskboot nao encontrado no aparelho (defina MB=<caminho>)"; exit 1; }
echo "magiskboot: \$MB"
B=\$(readlink -f /dev/block/by-name/boot)
dd if=\$B of=boot-cur.img bs=4M 2>/dev/null
md5sum boot-cur.img | cut -d' ' -f1 > boot-cur.md5
mkdir u s chk
(cd u && \$MB unpack -h ../boot-cur.img >/dev/null 2>&1)
(cd s && \$MB split ../zImage >/dev/null 2>&1)
\$MB hexpatch s/kernel 736B69705F696E697472616D667300 \
	77616E745F696E697472616D667300 >/dev/null 2>&1 || true
grep -q want_initramfs s/kernel || { echo "hexpatch falhou"; exit 1; }
cmp -s s/kernel_dtb u/kernel_dtb || echo "aviso: kernel_dtb do zip difere do atual (mantido o atual)"
grep -ao 'matheuslive_r8q_v[0-9.]*' u/kernel | head -1 > cur.ver || true
cp s/kernel u/kernel
(cd u && \$MB repack ../boot-cur.img ../boot-new.img >/dev/null 2>&1)
(cd chk && \$MB unpack ../boot-new.img >/dev/null 2>&1)
cmp chk/kernel s/kernel && cmp chk/ramdisk.cpio u/ramdisk.cpio && cmp chk/dtb u/dtb
md5sum boot-new.img | cut -d' ' -f1 > boot-new.md5
echo "atual: \$(cat boot-cur.md5)  nova: \$(cat boot-new.md5)"
EOF

# versao pelo kernel que ESTA na particao (pode diferir do que esta rodando)
# (lida antes do cp s/kernel u/kernel; depois dele o u/kernel ja e o novo)
CUR=$(ssh "$HOST" "cat $WD/cur.ver" | sed 's/.*_//')
MD5=$(ssh "$HOST" "cat $WD/boot-cur.md5")
BK=build/r8q/boot-${CUR:-atual}-$STAMP-${MD5:0:8}.img
if [ -e "$DIR/$BK" ]; then
	echo ">> backup ja existe (mesma particao): $BK"
else
	scp -q "$HOST:$WD/boot-cur.img" "$DIR/$BK"
	echo ">> backup: $BK"
fi

[ "$WRITE" = --write ] || { echo ">> preparado, nada gravado (use --write)"; exit 0; }

ssh "$HOST" 'sh -s' <<EOF
set -e
cd $WD
B=\$(readlink -f /dev/block/by-name/boot)
[ "\$(md5sum < \$B | cut -d' ' -f1)" = "\$(cat boot-cur.md5)" ] ||
	{ echo "particao mudou desde o backup, abortando"; exit 1; }
dd if=boot-new.img of=\$B bs=4M conv=fsync 2>/dev/null
sync; echo 3 > /proc/sys/vm/drop_caches
R=\$(md5sum < \$B | cut -d' ' -f1)
[ "\$R" = "\$(cat boot-new.md5)" ] && echo ">> gravado e relido: \$R" ||
	{ echo "!! md5 relido \$R difere da imagem nova"; exit 1; }
EOF

# --- companion junto do kernel (regra do usuario, 2026-12-18) ------------------
# Todo flash de kernel aprovado instala, NA MESMA HORA e sem pedir confirmacao, o
# companion da MESMA versao: os .ko do companion carregam o vermagic da versao e,
# com CONFIG_MODVERSIONS sem force-load, um companion de outra versao nao carrega
# (dongles Wi-Fi USB, CAN, usbip ficam fora). Rollback para um boot antigo
# reinstala o companion daquela versao (os versionados ficam em /data/adb/sd/ZIP/).
# A versao sai do nome do zip do kernel (..._v4.24.zip -> v4.24). Pular com
# NO_COMPANION=1; forcar um zip local com COMPANION=<arquivo>. O ksud nao esta no
# PATH do ssh: usar /data/adb/ksud. Falha aqui NAO desfaz o kernel ja gravado.
[ "${NO_COMPANION:-}" = 1 ] && { echo ">> companion: pulado (NO_COMPANION=1)"; exit 0; }

VER=$(basename "$ZIP" .zip); VER=${VER##*_}
SDZIP=/data/adb/sd/ZIP/nethunter-companion-${VARIANT:-r8q}-$VER.zip
if [ -n "${COMPANION:-}" ]; then
	scp -q "$COMPANION" "$HOST:$WD/companion.zip"
	CZ=$WD/companion.zip
elif ssh "$HOST" "[ -f '$SDZIP' ]"; then
	CZ=$SDZIP
elif [ -f "$DIR/build/${VARIANT:-r8q}/nethunter-companion-${VARIANT:-r8q}.zip" ]; then
	scp -q "$DIR/build/${VARIANT:-r8q}/nethunter-companion-${VARIANT:-r8q}.zip" "$HOST:$WD/companion.zip"
	CZ=$WD/companion.zip
else
	echo "!! companion da $VER nao encontrado (o KERNEL ja foi gravado ok)." >&2
	echo "!! defina COMPANION=<zip local> ou NO_COMPANION=1 e rode de novo." >&2
	exit 2
fi

if ssh "$HOST" "/data/adb/ksud module install '$CZ'"; then
	echo ">> companion instalado da $VER: $CZ (aplica no reboot)"
else
	echo "!! falha ao instalar o companion ($CZ); o KERNEL ja foi gravado (ok)." >&2
	echo "!! na mao: ssh $HOST /data/adb/ksud module install '$CZ'" >&2
	exit 2
fi
