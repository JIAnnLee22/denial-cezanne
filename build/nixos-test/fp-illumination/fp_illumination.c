// SPDX-License-Identifier: GPL-2.0-only
/*
 * fp_illumination: local fingerprint illumination character device for the
 * cezanne / Xiaomi j10 panel.  Exposes the linux-perpetua
 * /dev/fp_illumination ABI and drives the panel driver's existing sysfs
 * FOD HBM mode (hbm=2) while the trusted compositor holds the fd.
 */
#include <linux/fs.h>
#include <linux/fcntl.h>
#include <linux/init.h>
#include <linux/kernel.h>
#include <linux/miscdevice.h>
#include <linux/module.h>
#include <linux/mutex.h>
#include <linux/string.h>
#include <linux/uaccess.h>

#define FP_GET_INFO 0x80406100UL
#define FP_SET      0x40046101UL
#define HBM_PATH    "/sys/bus/mipi-dsi/devices/1400e000.dsi.0/hbm"

struct fp_panel_info {
	u32 version;
	u32 panel_width;
	u32 panel_height;
	u32 max_duration_ms;
	u32 enabled;
	u32 panel_on;
	char compatible[40];
};

static DEFINE_MUTEX(fp_lock);
static bool fp_opened;
static u32 fp_enabled;
static struct file *fp_hbm_file;

static int fp_hbm_write(bool on)
{
	loff_t pos = 0;
	const char *val = on ? "2\n" : "0\n";
	ssize_t n;

	if (IS_ERR_OR_NULL(fp_hbm_file))
		return -ENODEV;
	n = kernel_write(fp_hbm_file, val, 2, &pos);
	if (n != 2) {
		pr_err("fp_illumination: write %s -> %zd\n", HBM_PATH, n);
		return n < 0 ? (int)n : -EIO;
	}
	return 0;
}

static int fp_open(struct inode *inode, struct file *file)
{
	int ret = 0;

	mutex_lock(&fp_lock);
	if (fp_opened)
		ret = -EBUSY;
	else
		fp_opened = true;
	mutex_unlock(&fp_lock);
	return ret;
}

static int fp_release(struct inode *inode, struct file *file)
{
	mutex_lock(&fp_lock);
	if (fp_enabled) {
		fp_hbm_write(false);
		fp_enabled = 0;
	}
	fp_opened = false;
	mutex_unlock(&fp_lock);
	return 0;
}

static long fp_ioctl(struct file *file, unsigned int cmd, unsigned long arg)
{
	struct fp_panel_info info;
	u32 value;
	int ret;

	switch (cmd) {
	case FP_GET_INFO:
		memset(&info, 0, sizeof(info));
		info.version = 1;
		info.panel_width = 1080;
		info.panel_height = 2400;
		info.max_duration_ms = 30000;
		mutex_lock(&fp_lock);
		info.enabled = fp_enabled;
		mutex_unlock(&fp_lock);
		info.panel_on = 1;
		strscpy(info.compatible, "xiaomi,j10-38-08-0a",
			sizeof(info.compatible));
		if (copy_to_user((void __user *)arg, &info, sizeof(info)))
			return -EFAULT;
		return 0;

	case FP_SET:
		if (copy_from_user(&value, (void __user *)arg, sizeof(value)))
			return -EFAULT;
		if (value > 1)
			return -EINVAL;
		mutex_lock(&fp_lock);
		if (value == fp_enabled) {
			ret = 0;
		} else {
			ret = fp_hbm_write(value == 1);
			if (!ret)
				fp_enabled = value;
		}
		mutex_unlock(&fp_lock);
		return ret;

	default:
		return -ENOTTY;
	}
}

static const struct file_operations fp_fops = {
	.owner = THIS_MODULE,
	.open = fp_open,
	.release = fp_release,
	.unlocked_ioctl = fp_ioctl,
	.compat_ioctl = fp_ioctl,
};

static struct miscdevice fp_misc = {
	.minor = MISC_DYNAMIC_MINOR,
	.name = "fp_illumination",
	.fops = &fp_fops,
	.mode = 0600,
};

static int __init fp_init(void)
{
	int ret;

	fp_hbm_file = filp_open(HBM_PATH, O_WRONLY, 0);
	if (IS_ERR(fp_hbm_file)) {
		ret = PTR_ERR(fp_hbm_file);
		fp_hbm_file = NULL;
		pr_err("fp_illumination: open %s: %d\n", HBM_PATH, ret);
		return ret;
	}
	ret = misc_register(&fp_misc);
	if (ret) {
		pr_err("fp_illumination: misc_register: %d\n", ret);
		filp_close(fp_hbm_file, NULL);
		fp_hbm_file = NULL;
	} else {
		pr_info("fp_illumination: registered /dev/fp_illumination\n");
	}
	return ret;
}

static void __exit fp_exit(void)
{
	mutex_lock(&fp_lock);
	if (fp_enabled) {
		fp_hbm_write(false);
		fp_enabled = 0;
	}
	mutex_unlock(&fp_lock);
	misc_deregister(&fp_misc);
	if (!IS_ERR_OR_NULL(fp_hbm_file))
		filp_close(fp_hbm_file, NULL);
	fp_hbm_file = NULL;
}

module_init(fp_init);
module_exit(fp_exit);

MODULE_DESCRIPTION("cezanne local fingerprint illumination control");
MODULE_LICENSE("GPL");
