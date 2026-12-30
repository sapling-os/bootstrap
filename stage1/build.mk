D = /mnt/esp/stage1
S = /mnt/root/bootstrap/stamps
CROSS = xz-5.2.5 tar-1.15.1 bzip2-1.0.8 $(TOOLS) linux-headers binutils-source \
	cross-binutils gcc-source cross-gcc libgcc-first glibc-2.17 \
	libgcc libstdc++
TOOLS = findutils-4.2.33 sed-4.2.2 gawk-3.1.8 m4-1.4.7 bison-2.3 flex-2.6.4 bc-1.06
USERLAND = make-4.3 bash-4.4.18 coreutils-8.30 sed-4.8 grep-3.4 gawk-4.2.1 \
	tar-1.32 gzip-1.10 xz-5.2.5 diffutils-3.7 findutils-4.7.0 patch-2.7.6 \
	m4-1.4.18 bzip2-1.0.8 binutils-2.30
SEED = kernel gcc-4.7.4 gcc-libraries $(USERLAND)

all: seed-finish

cross = $(addprefix $(S)/,$(1))
seed = $(addprefix $(S)/seed-,$(1))
$(call cross,$(CROSS)): $(S)/%: ; +@/bin/sh $(D)/cross.sh $*
$(call seed,$(SEED)): $(S)/seed-%: ; +@/bin/sh $(D)/seed.sh $*
.PHONY: all seed-finish
seed-finish: $(call seed,$(SEED)) ; +@/bin/sh $(D)/seed.sh finish

# just ordering
$(call cross,xz-5.2.5 tar-1.15.1): | $(call cross,bzip2-1.0.8)
UNPACK = $(call cross,xz-5.2.5 tar-1.15.1)
$(call cross,$(TOOLS) binutils-source gcc-source): | $(UNPACK)
$(call cross,bison-2.3 flex-2.6.4): | $(call cross,m4-1.4.7)
$(call cross,bc-1.06): | $(call cross,bison-2.3 flex-2.6.4)
$(call cross,linux-headers): | $(call cross,$(TOOLS))
$(call cross,cross-binutils): | $(call cross,$(TOOLS) binutils-source)
$(call cross,cross-gcc): | $(call cross,cross-binutils gcc-source linux-headers)
$(call cross,libgcc-first): | $(call cross,cross-gcc)
$(call cross,glibc-2.17): | $(call cross,libgcc-first)
$(call cross,libgcc): | $(call cross,glibc-2.17)
$(call cross,libstdc++): | $(call cross,libgcc)

$(call seed,kernel): | $(call cross,cross-gcc)
$(call seed,gcc-4.7.4 $(USERLAND)): | $(call cross,libgcc)
$(call seed,gcc-libraries): | $(call cross,libstdc++) $(call seed,gcc-4.7.4)
