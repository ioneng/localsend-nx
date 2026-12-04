# Nintendo Switch build. Produces localsend-nx.nro.
#   make            build the Switch 1 .nro
#   make PLATFORM=switch2   experimental Switch 2 build (requires libounce)
#   make send       upload and launch over the network with nxlink (hbmenu must be in nxlink mode)
#   make -f Makefile.host   desktop build for testing

DEVKITPRO ?= /opt/devkitpro
export DEVKITPRO
PLATFORM ?= switch1
.DEFAULT_GOAL := all

ifeq ($(PLATFORM),switch2)
include $(DEVKITPRO)/libounce/switch2_rules
else ifeq ($(PLATFORM),switch1)
include $(DEVKITPRO)/libnx/switch_rules
else
$(error Unsupported PLATFORM '$(PLATFORM)' (use switch1 or switch2))
endif

# macOS ships GNU Make 3.81, which doesn't search the PATH exported by base_tools.
TOOLS := $(DEVKITPRO)/devkitA64/bin/aarch64-none-elf-
CC    := $(TOOLS)gcc
CXX   := $(TOOLS)g++
AR    := $(TOOLS)gcc-ar
NACPTOOL := $(DEVKITPRO)/tools/bin/nacptool
ELF2NRO  := $(DEVKITPRO)/tools/bin/elf2nro

APP_TITLE   := LocalSend NX
APP_AUTHOR  := azselim
APP_VERSION := 0.2.0
APP_ICON    := assets/icon.jpg

TARGET  := localsend-nx
OUT     := build
ARCH     := -march=armv8-a+crc+crypto -mtune=cortex-a57 -mtp=soft -fPIE
ifeq ($(PLATFORM),switch2)
# Keep incompatible object files and output names separate from Switch 1.
APP_TITLE := LocalSend NX2
TARGET    := localsend-nx2
OUT       := build-switch2
ARCH      := $(SWITCH2_CPU) -mtp=soft -fPIE
# Our custom recipes must consume the flags normally used by the SDK rules.
PLATFORM_CPPFLAGS := $(CPPFLAGS)
PLATFORM_LIBPATHS := $(OVERLAY_LIBPATHS)
endif

MBEDTLS := $(OUT)/mbedtls/libmbedtls_lsnx.a
DEFINES  := -D__SWITCH__ -DAPP_VERSION_STRING='"$(APP_VERSION)"' \
	-DMBEDTLS_USER_CONFIG_FILE='"lsnx_mbedtls_config.h"'
INCLUDES := -Isource/core -Isource/ui -Ithird_party/mbedtls/include -Ithird_party/config \
	-isystem $(LIBNX)/include -isystem $(PORTLIBS)/include -isystem $(PORTLIBS)/include/freetype2

CXXFLAGS := -g -O2 -ffunction-sections -fdata-sections $(ARCH) $(PLATFORM_CPPFLAGS) $(DEFINES) $(INCLUDES) \
	-std=gnu++20 -Wall -Wextra -Wno-unused-parameter
LDFLAGS  := -specs=$(LIBNX)/switch.specs -g $(ARCH) -Wl,--gc-sections -Wl,-Map,$(OUT)/$(TARGET).map
LIBS     := $(PLATFORM_LIBPATHS) -L$(PORTLIBS)/lib -L$(LIBNX)/lib $(MBEDTLS) -lfreetype -lpng -lturbojpeg -lbz2 -lz -lnx

SRC := $(wildcard source/core/*.cpp) $(wildcard source/ui/*.cpp) $(wildcard source/switch/*.cpp)
OBJ := $(patsubst %.cpp,$(OUT)/obj/%.o,$(SRC))

NROFLAGS := --icon=$(APP_ICON) --nacp=$(OUT)/$(TARGET).nacp --romfsdir=romfs

all: $(TARGET).nro

$(MBEDTLS):
	@sh scripts/fetch-mbedtls.sh
	@$(MAKE) --no-print-directory -f third_party/mbedtls.mk OUT=$(OUT)/mbedtls CC="$(CC)" AR="$(AR)" \
		EXTRA_CFLAGS="$(ARCH) $(PLATFORM_CPPFLAGS) -D__SWITCH__ -ffunction-sections -fdata-sections -I$(LIBNX)/include"

$(OUT)/obj/%.o: %.cpp $(MBEDTLS)
	@mkdir -p $(dir $@)
	@echo $<
	@$(CXX) $(CXXFLAGS) -MMD -c $< -o $@

$(OUT)/$(TARGET).elf: $(OBJ) $(MBEDTLS)
	@echo linking $(notdir $@)
	@$(CXX) $(LDFLAGS) $(OBJ) $(LIBS) -o $@

$(OUT)/$(TARGET).nacp: Makefile
	@mkdir -p $(OUT)
	@$(NACPTOOL) --create "$(APP_TITLE)" "$(APP_AUTHOR)" "$(APP_VERSION)" $@

$(TARGET).nro: $(OUT)/$(TARGET).elf $(OUT)/$(TARGET).nacp $(APP_ICON) $(shell find romfs -type f)
	@$(ELF2NRO) $< $@ $(NROFLAGS)
	@echo built ... $@

send: $(TARGET).nro
	nxlink -s $(TARGET).nro

clean:
	rm -rf $(OUT) $(TARGET).nro

-include $(shell find $(OUT)/obj -name '*.d' 2>/dev/null)

.PHONY: all send clean
