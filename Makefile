include $(TOPDIR)/rules.mk

PKG_NAME:=gl-wol
PKG_VERSION:=1.0.0
PKG_RELEASE:=1
PKG_LICENSE:=MIT
PKG_MAINTAINER:=dengrb1

include $(INCLUDE_DIR)/package.mk

define Build/Prepare
	$(MKDIR_P) $(PKG_BUILD_DIR)
endef

define Package/gl-wol
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Private-network Wake-on-LAN panel
  URL:=https://github.com/dengrb1/gl-wol-openwrt
  DEPENDS:=+uhttpd +libustream-openssl +openssl-util
endef

define Package/gl-wol/description
An authenticated, low-memory Wake-on-LAN panel for OpenWrt. It exposes a
dedicated HTTPS listener only on the configured private-network address.
endef

define Build/Compile
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) -D_DEFAULT_SOURCE -Wall -Wextra -Werror -Os \
		-o $(PKG_BUILD_DIR)/wol-send $(CURDIR)/src/wol-send.c
endef

define Package/gl-wol/install
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) $(CURDIR)/files/etc/config/gl-wol $(1)/etc/config/gl-wol
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) $(CURDIR)/files/etc/init.d/gl-wol $(1)/etc/init.d/gl-wol
	$(INSTALL_BIN) $(CURDIR)/files/etc/init.d/gl-wol-cloudflared $(1)/etc/init.d/gl-wol-cloudflared
	$(INSTALL_DIR) $(1)/etc/gl-wol
	$(INSTALL_CONF) $(CURDIR)/files/etc/gl-wol/clients.conf $(1)/etc/gl-wol/clients.conf
	$(INSTALL_DIR) $(1)/usr/share/gl-wol
	$(INSTALL_DATA) $(CURDIR)/files/usr/share/gl-wol/cloudflare-token.env.example $(1)/usr/share/gl-wol/cloudflare-token.env.example
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(CURDIR)/files/usr/sbin/gl-wolctl $(1)/usr/sbin/gl-wolctl
	$(INSTALL_DIR) $(1)/usr/libexec/gl-wol
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/wol-send $(1)/usr/libexec/gl-wol/wol-send
	$(INSTALL_DATA) $(CURDIR)/scripts/url_decode.awk $(1)/usr/libexec/gl-wol/url_decode.awk
	$(INSTALL_DIR) $(1)/www/gl-wol/cgi-bin
	$(INSTALL_BIN) $(CURDIR)/files/www/cgi-bin/wol $(1)/www/gl-wol/cgi-bin/wol
endef

define Package/gl-wol/conffiles
/etc/config/gl-wol
/etc/gl-wol/clients.conf
endef

define Package/gl-wol/postinst
#!/bin/sh
[ -n "$$IPKG_INSTROOT" ] && exit 0
/etc/init.d/gl-wol enable
/etc/init.d/gl-wol setup
/etc/init.d/gl-wol start
endef

define Package/gl-wol/prerm
#!/bin/sh
[ -n "$$IPKG_INSTROOT" ] && exit 0
/etc/init.d/gl-wol stop
/etc/init.d/gl-wol disable
endef

$(eval $(call BuildPackage,gl-wol))
