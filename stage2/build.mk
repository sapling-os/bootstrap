D = /mnt/esp/stage2
S = /var/lib/sapling/stamps
stamp = $(addprefix $(S)/,$(1))

BASE = zlib-1.3.2 bzip2-1.0.8 perl-5.44.0 bison-3.8.2 flex-2.6.4 bc-7.0.3 pkgconf-3.0.5 \
	busybox-1.38.0 dosfstools-4.2 npth-1.8 libgpg-error-1.62 zstd-1.5.7 file-5.48
MORE = Python-3.14.7 openssl-3.5.10 elfutils-0.195 libcap-2.78 ninja-1.13.2 \
	meson-1.12.0 cmake-3.31.12 texinfo-7.3 util-linux-2.42.2 e2fsprogs-1.47.4 \
	bubblewrap-0.13.1 cacert curl-8.24.0 git-2.98.0 libgcrypt-1.12.5 \
	libassuan-3.0.2 libksba-1.9.2 gnupg-2.5.25 linux-7.3.11 autoconf-2.73 \
	automake-1.18.1 BLAKE3-1.8.9 kmod-34.2 libnl-3.12.0 iw-6.17 \
	wpa_supplicant-2.12.2 wireless-regdb-2026.09.03
RUST = rust-source mrustc llvm rust-std rustc-seed cargo-seed rust graft

all: $(call stamp,$(BASE) $(MORE) $(RUST))

$(call stamp,gcc-10.4.0): ; +@bash $(D)/toolchain.sh
$(call stamp,$(BASE) $(MORE)): $(S)/%: ; +@bash $(D)/pkg.sh $*
$(call stamp,$(RUST)): $(S)/%: ; +@bash $(D)/rust.sh $*
.PHONY: all

# just ordering
$(call stamp,$(BASE) rust-source): | $(call stamp,gcc-10.4.0)
$(call stamp,Python-3.14.7 elfutils-0.195): | \
	$(call stamp,zlib-1.3.2 bzip2-1.0.8 pkgconf-3.0.5)
$(call stamp,openssl-3.5.10 texinfo-7.3 cacert): | $(call stamp,perl-5.44.0)
$(call stamp,libcap-2.78): | $(call stamp,perl-5.44.0 pkgconf-3.0.5)
$(call stamp,autoconf-2.73): | $(call stamp,perl-5.44.0)
$(call stamp,automake-1.18.1): | $(call stamp,autoconf-2.73)
$(call stamp,file-5.48): | $(call stamp,zlib-1.3.2 bzip2-1.0.8 zstd-1.5.7)
$(call stamp,Python-3.14.7): | $(call stamp,openssl-3.5.10)
$(call stamp,ninja-1.13.2 meson-1.12.0): | $(call stamp,Python-3.14.7)
$(call stamp,cmake-3.31.12): | $(call stamp,zlib-1.3.2)
$(call stamp,util-linux-2.42.2): | $(call stamp,bison-3.8.2 flex-2.6.4 pkgconf-3.0.5)
$(call stamp,e2fsprogs-1.47.4): | $(call stamp,util-linux-2.42.2)
$(call stamp,bubblewrap-0.13.1): | $(call stamp,ninja-1.13.2 meson-1.12.0 libcap-2.78)
$(call stamp,curl-8.24.0): | $(call stamp,openssl-3.5.10 zlib-1.3.2 pkgconf-3.0.5 cacert)
$(call stamp,git-2.98.0): | $(call stamp,curl-8.24.0)
$(call stamp,libgcrypt-1.12.5 libassuan-3.0.2 libksba-1.9.2): | $(call stamp,libgpg-error-1.62)
$(call stamp,gnupg-2.5.25): | \
	$(call stamp,npth-1.8 libgcrypt-1.12.5 libassuan-3.0.2 libksba-1.9.2 zlib-1.3.2)
$(call stamp,linux-7.3.11): | $(call stamp,bison-3.8.2 flex-2.6.4 bc-7.0.3 \
	perl-5.44.0 Python-3.14.7 elfutils-0.195 openssl-3.5.10 kmod-34.2)
$(call stamp,BLAKE3-1.8.9): | $(call stamp,gcc-10.4.0)
$(call stamp,kmod-34.2): | $(call stamp,ninja-1.13.2 meson-1.12.0 pkgconf-3.0.5)
$(call stamp,wireless-regdb-2026.09.03): | $(call stamp,Python-3.14.7)
$(call stamp,libnl-3.12.0): | $(call stamp,bison-3.8.2 flex-2.6.4 pkgconf-3.0.5)
$(call stamp,iw-6.17): | $(call stamp,libnl-3.12.0)
$(call stamp,wpa_supplicant-2.12.2): | $(call stamp,libnl-3.12.0 openssl-3.5.10)

$(call stamp,mrustc): | $(call stamp,rust-source zlib-1.3.2)
$(call stamp,llvm): | $(call stamp,rust-source cmake-3.31.12 Python-3.14.7)
$(call stamp,rust-std): | $(call stamp,mrustc)
$(call stamp,rustc-seed): | $(call stamp,rust-std llvm util-linux-2.42.2)
$(call stamp,cargo-seed): | $(call stamp,rust-std openssl-3.5.10 curl-8.24.0)
$(call stamp,rust): | $(call stamp,rustc-seed cargo-seed)
$(call stamp,graft): | $(call stamp,rust bubblewrap-0.13.1)
