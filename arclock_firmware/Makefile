# Pomocný program priv/wifi_ps (vypnutí úsporného režimu Wi-Fi, viz
# ArclockFirmware.WifiPowerSave). Překládá ho elixir_make jen pro Pi: Nerves
# nastaví CROSSCOMPILE, CC, CFLAGS (--sysroot) a NERVES_SDK_SYSROOT.
# Na hostu (testy) se nepřekládá nic – libnl tam být nemusí.

PRIV = $(MIX_APP_PATH)/priv
BIN  = $(PRIV)/wifi_ps

ifeq ($(CROSSCOMPILE),)
all:
	@:
else
all: $(BIN)

$(BIN): c_src/wifi_ps.c Makefile
	@mkdir -p $(PRIV)
	$(CC) $(CFLAGS) -Wall -Wextra -I$(NERVES_SDK_SYSROOT)/usr/include/libnl3 $< -o $@ \
		$(LDFLAGS) -lnl-genl-3 -lnl-3
	$(CROSSCOMPILE)-strip $@
endif

clean:
	$(RM) $(BIN)

.PHONY: all clean
