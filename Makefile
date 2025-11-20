# Usage:
# make build-odin                  // build odin compiler (odin executable in vendor/odin)
# make | make release | make debug // build iris and libs
# make clean                       // removes iris and lib artifacts

NAME := iris
ODIN := ./vendor/odin/odin

UNAME_OS := $(shell uname)
UNAME_ARCH := $(shell uname -m)

FFMPEG_LIBS = libavcodec libavformat libswscale libavutil
MINIAUDIO_LIB := ./vendor/odin/vendor/miniaudio/lib/miniaudio.a
VIDFRAME_LIB := ./vendor/odin/vendor/miniaudio/lib/libvidframe.a
RAYLIB_LIB := ./vendor/raylib/src/libraylib.a

ifeq ($(UNAME_OS),Linux)
	OS := linux

	ifeq ($(UNAME_ARCH),aarch64) # assuming arm64 linux is raspberry pi
		RAYLIB_BUILD_FLAGS ?= PLATFORM=PLATFORM_DRM GRAPHICS=GRAPHICS_API_OPENGL_ES3
		LINKER_FLAGS += -ldrm -lgbm -lEGL -lGLESv2
		EXTRA_FLAGS += -define:PLATFORM_RASPBERRY_PI=true
	endif
endif
ifeq ($(UNAME_OS),Darwin)
	OS := macos
endif

LINKER_FLAGS += $(shell pkg-config --libs $(FFMPEG_LIBS))

all: release

build-odin:
	$(MAKE) -C vendor/odin release-native

$(MINIAUDIO_LIB):
	@echo --- Building miniaudio...
	$(MAKE) -C vendor/odin/vendor/miniaudio/src

$(VIDFRAME_LIB):
	@echo --- Building libvidframe...
	$(MAKE) -C vendor/libvidframe

$(RAYLIB_LIB):
	@echo --- Building raylib...
	$(MAKE) -C vendor/raylib/src $(RAYLIB_BUILD_FLAGS)
	cp $(RAYLIB_LIB) vendor/odin/vendor/raylib/$(OS)/libraylib.a

BUILD_CMD := mkdir -p ./out && $(ODIN) build src -out:out/$(NAME) -extra-linker-flags="$(LINKER_FLAGS)" $(EXTRA_FLAGS)

debug: $(MINIAUDIO_LIB) $(RAYLIB_LIB) $(VIDFRAME_LIB)
	@echo --- Building iris...
	$(BUILD_CMD) -debug

release: $(MINIAUDIO_LIB) $(RAYLIB_LIB) $(VIDFRAME_LIB)
	@echo --- Building iris...
	$(BUILD_CMD)
	@echo --- Done!

clean:
	@echo --- Removing miniaudio artifacts...
	rm -f $(MINIAUDIO_LIB)
	@echo --- Removing libvidframe artifacts...
	$(MAKE) clean -C vendor/libvidframe
	@echo --- Removing raylib artifacts...
	$(MAKE) clean -C vendor/raylib/src
	@echo --- Removing iris artifacts...
	rm -f out/$(NAME)
	rm -rf out/*.dSYM
	@echo --- Done!
