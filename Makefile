CXX ?= c++
CXXFLAGS ?= -O2
CXXFLAGS += -std=c++17 -Wall -Wextra -Wpedantic
CPPFLAGS += -Isrc

TARGET := ttfx
SOURCES := src/main.cpp src/terminal.cpp src/effects.cpp src/registry.cpp src/rng.cpp
HOST_SYSTEM := $(shell uname -s)
BUILD_TAG := $(HOST_SYSTEM)-$(shell uname -m)
BUILD_DIR := build/$(BUILD_TAG)
PLATFORM_TARGET := $(BUILD_DIR)/$(TARGET)
TERMINAL_TEST := $(BUILD_DIR)/terminal-session-test
OBJECTS := $(patsubst src/%.cpp,$(BUILD_DIR)/%.o,$(SOURCES))
DEPENDENCIES := $(OBJECTS:.o=.d)
PACKAGE_VERSION := $(shell sed -n 's/.*kVersion = "\([^"]*\)";/\1/p' src/version.h)
PACKAGE_REVISION ?= 1

.PHONY: all clean test install hpkg

all: $(PLATFORM_TARGET)
	cp $(PLATFORM_TARGET) $(TARGET)

$(PLATFORM_TARGET): $(OBJECTS)
	$(CXX) $(CXXFLAGS) $(OBJECTS) -o $@

$(BUILD_DIR)/%.o: src/%.cpp
	mkdir -p $(BUILD_DIR)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -MMD -MP -c $< -o $@

-include $(DEPENDENCIES)

$(TERMINAL_TEST): tests/terminal_session.cpp src/terminal.cpp src/terminal.h
	mkdir -p $(BUILD_DIR)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) tests/terminal_session.cpp src/terminal.cpp -o $@

test: all $(TERMINAL_TEST)
	./tests/smoke.sh ./$(TARGET)
	./tests/terminal-session.sh ./$(TERMINAL_TEST)

install: all
	install -d "$(DESTDIR)$(PREFIX)/bin"
	install -m 755 $(TARGET) "$(DESTDIR)$(PREFIX)/bin/ttfx"

ifeq ($(HOST_SYSTEM),Haiku)
hpkg: $(PLATFORM_TARGET)
	@set -eu; \
	command -v package >/dev/null || { echo "Haiku's package tool is required." >&2; exit 1; }; \
	arch=$$(getarch) && test -n "$$arch" || { echo "Cannot determine the Haiku architecture." >&2; exit 1; }; \
	test -n "$(PACKAGE_VERSION)" || { echo "Cannot read the version from src/version.h." >&2; exit 1; }; \
	case "$(PACKAGE_REVISION)" in \
		''|0*|*[!0-9]*) echo "PACKAGE_REVISION must be a positive integer." >&2; exit 1 ;; \
	esac; \
	name="ttfx_haiku-$(PACKAGE_VERSION)-$(PACKAGE_REVISION)-$$arch.hpkg"; \
	stage=$$(mktemp -d "$(abspath $(BUILD_DIR))/hpkg.XXXXXX"); \
	trap 'rm -rf "$$stage"' EXIT; \
	trap 'exit 1' HUP INT TERM; \
	install -d "$$stage/root/bin" "$$stage/root/data/licenses"; \
	install -m 755 "$(PLATFORM_TARGET)" "$$stage/root/bin/ttfx"; \
	install -m 644 LICENSE "$$stage/root/data/licenses/ttfx_haiku"; \
	sed -e 's/@VERSION@/$(PACKAGE_VERSION)/g' \
		-e 's/@REVISION@/$(PACKAGE_REVISION)/g' \
		-e "s/@ARCH@/$$arch/g" packaging/PackageInfo.in > "$$stage/root/.PackageInfo"; \
	package create -C "$$stage/root" "$$stage/$$name"; \
	mv -f "$$stage/$$name" "$(BUILD_DIR)/$$name"; \
	echo "Created $(BUILD_DIR)/$$name"
else
hpkg:
	@echo "Run make hpkg on Haiku to package a native ttfx binary." >&2
	@exit 1
endif

clean:
	rm -rf build $(TARGET)

PREFIX ?= /boot/system/non-packaged
