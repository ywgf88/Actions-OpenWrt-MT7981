	DEVICE_VENDOR := Cetron
	DEVICE_MODEL := CT3003
	DEVICE_VARIANT := (OpenWrt U-Boot layout)
	DEVICE_DTS := mt7981b-cetron-ct3003-ubootmod
	DEVICE_DTS_DIR := ../dts
	SUPPORTED_DEVICES += cetron,ct3003-ubootmod
	DEVICE_PACKAGES := kmod-mt7915e kmod-mt7981-firmware mt7981-wo-firmware
	UBINIZE_OPTS := -E 5
	BLOCKSIZE := 128k
	PAGESIZE := 2048
	KERNEL_IN_UBI := 1
	UBOOTENV_IN_UBI := 1
	IMAGES := sysupgrade.itb
	KERNEL_INITRAMFS_SUFFIX := -recovery.itb
	KERNEL := kernel-bin | gzip
	KERNEL_INITRAMFS := kernel-bin | lzma | \
		fit lzma $$(KDIR)/image-$$(firstword $$(DEVICE_DTS)).dtb with-initrd | pad-to 64k
	IMAGE/sysupgrade.itb := append-kernel | \
		fit gzip $$(KDIR)/image-$$(firstword $$(DEVICE_DTS)).dtb external-static-with-rootfs | append-metadata
	DEVICE_COMPAT_VERSION := 1.2
	DEVICE_COMPAT_MESSAGE := Flash layout changes require bootloader update
	# 只补 BL2（preloader）产物：CPU 超频改的就是 BL2 里的 ARMPLL 初始化。
	# 变体与 ImmortalWrt 的 cetron_ct3003-ubootmod 一致（SPI-NAND + DDR3 1866），
	# 该 staged 文件由 360T7 的 U-Boot 包在同一次构建里产出（同一个 ATF 变体）。
	# U-Boot 本体（bl31-uboot.fip）仍沿用设备上已有的，不在这里生成、也不覆盖。
	ARTIFACTS := preloader.bin
	ARTIFACT/preloader.bin := mt7981-bl2 spim-nand-ddr3-1866
