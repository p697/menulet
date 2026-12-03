#!/bin/sh
set -eu

# TonightWidgetContent uses drink illustrations and fonts, never brand portraits.
# SwiftPM copies the entire Ink resource bundle into each consuming executable.
# Remove only this extension's unused copy, after resources are copied and before signing.
[ "${TARGET_NAME:-}" = "XiaojiudanWidgets" ] || exit 1
test -n "${TARGET_BUILD_DIR:-}"
test -n "${UNLOCALIZED_RESOURCES_FOLDER_PATH:-}"
case "$UNLOCALIZED_RESOURCES_FOLDER_PATH" in
  XiaojiudanWidgets.appex) ;;
  *) echo "Unexpected widget resource path" >&2; exit 1 ;;
esac
portraits="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/Kit_Ink.bundle/Bottles"
if [ -d "$portraits" ]; then
    rm -rf -- "$portraits"
fi
