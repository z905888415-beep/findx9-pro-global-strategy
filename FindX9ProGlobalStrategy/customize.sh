#!/system/bin/sh

ui_print "*******************************"
ui_print " Find X9 Pro Performance Kit"
ui_print " Global Strategy 1.0 - MTK Adaptive Bridge"
ui_print " No optimizer is enabled until applied"
ui_print "*******************************"

if command -v set_perm_recursive >/dev/null 2>&1; then
    set_perm_recursive "$MODPATH" 0 0 0644 0644
    set_perm_recursive "$MODPATH/scripts" 0 0 0755 0755
else
    chmod 0644 "$MODPATH"/* 2>/dev/null
    chmod 0644 "$MODPATH"/config/* 2>/dev/null
    chmod 0755 "$MODPATH"/customize.sh "$MODPATH"/post-fs-data.sh "$MODPATH"/service.sh "$MODPATH"/action.sh 2>/dev/null
    chmod 0755 "$MODPATH"/scripts/* 2>/dev/null
fi
