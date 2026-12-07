# Else exist specifically for clang
ifeq ($(CXX),g++)
    EXTRA_FLAGS = --no-gnu-unique
else
    EXTRA_FLAGS =
endif

CXXFLAGS ?= -O2
CXXFLAGS += -shared -fPIC -std=c++2b -Wno-c++11-narrowing
INCLUDES = `pkg-config --cflags cairo pixman-1 libdrm hyprland libinput libudev wayland-server xkbcommon`
LIBS = `pkg-config --libs cairo`

SRC = main.cpp barDeco.cpp BarPassElement.cpp lookDeco.cpp genie.cpp csd.cpp glass.cpp glassLayer.cpp
TARGET = minebars.so

all: $(TARGET)

$(TARGET): $(SRC) $(wildcard *.hpp)
	$(CXX) $(CXXFLAGS) $(LDFLAGS) $(EXTRA_FLAGS) $(CPPFLAGS) $(INCLUDES) $(SRC) -o $@ $(LIBS)

clean:
	rm ./$(TARGET)

meson-build:
	mkdir -p build
	cd build && meson .. && ninja

.PHONY: all meson-build clean
