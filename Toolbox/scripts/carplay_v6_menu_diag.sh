#!/bin/sh
# Show whether the native MMI menu classes reached the stock HMI factories.
set -u

STATE=/tmp/carplay-v6-menu.state
echo "CarPlay V6 native MMI menu diagnostics"
echo "State file: $STATE"
echo "----------------------------------------------"
if [ -s "$STATE" ]; then
    cat "$STATE"
    echo "----------------------------------------------"
    if grep -q 'factoryPatch:drawers:patched' "$STATE" 2>/dev/null; then
        echo "RESULT: MENU PATCH ACTIVE"
    else
        echo "RESULT: INCOMPLETE - activator/factory may not be using the V6 jar"
    fi
else
    echo "RESULT: NO MENU STATE"
    echo "The V6 menu classes did not reach the Connectivity HMI factory."
fi
