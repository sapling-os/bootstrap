# R=prefix O=scratch L=lists
CC = gcc -O2 -w
M = /mnt/esp/sources/musl-1.1.24
SRC = $(R)/src

obj = $(addsuffix .o,$(basename $(subst /,_,$(1))))
read = $(shell cat $(1))

# these clash with musl
rename = main.c src/test.c
compile = $(if $(filter $(rename),$(1)),sed 's/bsd_signal/my_&/g;s/eaccess/my_&/g' $(1) | \
	$(CC) $(2) -Isrc -x c -c -,$(CC) $(2) -c $(1))

# name, srcdir, files, flags
define objects
$(1)_objs := $(addprefix $(O)/$(1)/,$(call obj,$(3)))
$(foreach s,$(3),$(eval $(O)/$(1)/$(call obj,$(s)): $(2)/$(s) ; @cd $(2) && $(call compile,$(s),$(4)) -o $$@))
$$($(1)_objs): | $(O)/$(1)
$(O)/$(1): ; @mkdir -p $$@
endef

ifeq ($(MAKECMDGOALS),libc)
MFLAGS_C = -std=gnu99 -nostdinc -ffreestanding -fno-strict-aliasing \
	-D_XOPEN_SOURCE=700 -DSYSCALL_NO_TLS -I./arch/i386 -I./arch/generic \
	-Iobj/src/internal -I./src/include -I./src/internal -Iobj/include -I./include
$(eval $(call objects,musl,$(M),$(call read,$(M)/stage1.list),$(MFLAGS_C)))

libc: $(O)/libc.a
$(O)/libc.a: $(musl_objs)
	@rm -f $@; cd $(O)/musl && ar rcD $@ $(notdir $(musl_objs))
else
$(eval $(call objects,make,/mnt/esp/sources/make-3.82,$(call read,$(L)/make.list),\
	-DHAVE_CONFIG_H -I. -Iglob))
$(eval $(call objects,bash,$(SRC)/bash-2.05b,$(call read,$(L)/bash.list),\
	-DHAVE_CONFIG_H -DSHELL '-DPROGRAM="bash"' '-DCONF_HOSTTYPE="i386"' \
	'-DCONF_OSTYPE="linux-musl"' '-DCONF_MACHTYPE="i386-pc-linux-musl"' \
	'-DCONF_VENDOR="pc"' -I. -I./include -I./lib -I./builtins))
$(eval $(call objects,grep,$(SRC)/grep-2.4,\
	$(call read,$(L)/grep.list) src/egrepmat.c src/fgrepmat.c,\
	-DHAVE_CONFIG_H '-DLOCALEDIR="/nonexistent"' -I. -Isrc -Iintl))
CORE = -DHAVE_CONFIG_H '-DLIBDIR="$(R)/lib"' '-DLOCALEDIR="/nonexistent"' \
	'-DSHAREDIR="$(R)/share"' -I. -Ilib -Isrc
$(eval $(call objects,corelib,$(SRC)/coreutils-5.0,$(call read,$(L)/coreutils-lib.list),$(CORE)))
$(eval $(call objects,core,$(SRC)/coreutils-5.0,$(call read,$(L)/coreutils-src.list),$(CORE)))

GREPS = grep egrep fgrep
COPIERS = cp mv rm ls install
CORES = $(call read,$(L)/coreutils-progs.list) $(COPIERS)
BIN = $(O)/bin
tools: $(addprefix $(BIN)/,make bash $(GREPS) $(CORES))

LINK = @mkdir -p $(BIN); $(CC) -static -o $@ $^
$(BIN)/make: $(make_objs) ; $(LINK)
$(BIN)/bash: $(bash_objs) ; $(LINK)
grep_common = $(filter-out %mat.o,$(grep_objs))
$(addprefix $(BIN)/,$(GREPS)): $(BIN)/%: $(O)/grep/src_%mat.o $(grep_common) ; $(LINK)

c = $(addprefix $(O)/core/src_,$(addsuffix .o,$(1)))
$(O)/libfetish.a: $(corelib_objs) ; @rm -f $@; ar rcD $@ $^
$(BIN)/cp $(BIN)/install: $(call c,copy cp-hash)
$(BIN)/mv: $(call c,copy cp-hash remove)
$(BIN)/rm: $(call c,remove)
$(BIN)/ls: $(call c,ls-ls)
$(addprefix $(BIN)/,$(CORES)): $(BIN)/%: $(O)/core/src_%.o $(O)/libfetish.a
	@mkdir -p $(BIN); $(CC) -static -o $@ $(filter-out %.a,$^) $(O)/libfetish.a
endif
