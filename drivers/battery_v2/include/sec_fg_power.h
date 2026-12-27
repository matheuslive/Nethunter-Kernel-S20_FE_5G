/*
 * sec_fg_power.h
 * Ponte entre o sec_battery (no /sys/class/power_supply/battery/batt_fg_power)
 * e as medidas de potencia do fuel gauge MAX77705 (kernel NetHunter r8q,
 * v4.28).
 *
 * This software is licensed under the terms of the GNU General Public
 * License version 2, as published by the Free Software Foundation.
 */
#ifndef __SEC_FG_POWER_H
#define __SEC_FG_POWER_H __FILE__

#include <linux/errno.h>

/* Mesmas unidades e escalas do "[FG power]" do kmsg. */
struct sec_fg_power {
	int isys;	/* ISYS (0x43), mA */
	int isys_avg;	/* AvgISYS (0x4B), mA */
	int vsys;	/* VSYS (0xB1), mV */
	int iin;	/* IIN (0xD0), mA */
	int vbyp;	/* VBYP (0xB3), mV */
};

#if IS_BUILTIN(CONFIG_FUELGAUGE_MAX77705)
/* Leitura fresca dos 5 registradores numa secao so sob o i2c_lock do MFD:
 * uma transacao i2c de 2 bytes por registrador, sem retry, sem kmsg e sem
 * mexer em nenhum estado do fuel gauge. 0 ou -EIO (falha de i2c) / -ENODEV
 * (sem fuel gauge). Em erro, *out sai zerado.
 */
int max77705_fg_get_power(struct sec_fg_power *out);
#else
static inline int max77705_fg_get_power(struct sec_fg_power *out)
{
	*out = (struct sec_fg_power){ 0 };
	return -ENODEV;
}
#endif

#endif /* __SEC_FG_POWER_H */
