#!/usr/bin/env bash
#
# Generate the EarthResourceML 3.0 XSDs from erml.qea with ShapeChange,
# using shapechange/erml-xsd.xml. Written for Cygwin on Windows.
#
# Needs:
#   - Enterprise Architect installed (ShapeChange reads the .qea through EA's Java API)
#   - Windows Java 21 or later (64-bit recommended; 32-bit also works)
#   - ShapeChange 4.0.0, unzipped from
#     https://github.com/ShapeChange/ShapeChange/releases/download/4.0.0/ShapeChange-4.0.0.zip
#   - Internet access (the config pulls standard rules and mappings from shapechange.net)
#
# Usage, from anywhere:
#   SC_HOME=/cygdrive/c/tools/ShapeChange-4.0.0 shapechange/run-xsd.sh
#
# Settings (environment variables, all optional except where the default is wrong):
#   SC_HOME    folder holding ShapeChange-4.0.0.jar   (default /cygdrive/c/ShapeChange-4.0.0)
#   SC_JAR     jar name                              (default ShapeChange-4.0.0.jar)
#   JAVA       Windows java.exe to use               (default: java on PATH)
#   EA_HOME    EA installation folder                (default: first of the two usual folders)
#   JAVA_OPTS  extra JVM options                     (default -Xmx4g -Djava.net.useSystemProxies=true)
# Any arguments are passed on to ShapeChange (for example -x 'val' 'rep').
#
# Close erml.qea in Enterprise Architect before running.

set -euo pipefail

SC_HOME="${SC_HOME:-/cygdrive/c/ShapeChange-4.0.0}"
SC_JAR="${SC_JAR:-ShapeChange-4.0.0.jar}"
JAVA="${JAVA:-java}"
# useSystemProxies makes Java use the Windows proxy settings, so it can reach shapechange.net
# for the config schema and the standard rules, aliases and mappings.
JAVA_OPTS="${JAVA_OPTS:--Xmx4g -Djava.net.useSystemProxies=true}"

# Run from the repository root: the config's paths (erml.qea, shapechange/results/...)
# are relative to it.
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

CONFIG="shapechange/erml-xsd.xml"
MODEL="erml.qea"
OUT_DIR="shapechange/results/xsd"
LOG_FILE="shapechange/results/log.xml"

die() { echo "error: $*" >&2; exit 1; }

command -v cygpath >/dev/null 2>&1 || die "cygpath not found: run this from a Cygwin shell"
[ -f "$CONFIG" ] || die "config not found: $REPO_ROOT/$CONFIG"
[ -f "$MODEL" ]  || die "model not found: $REPO_ROOT/$MODEL"
[ -f "$SC_HOME/$SC_JAR" ] || die "ShapeChange jar not found: $SC_HOME/$SC_JAR (set SC_HOME or SC_JAR)"
command -v "$JAVA" >/dev/null 2>&1 || die "java not found: put Java 21+ on PATH or set JAVA"

# Java version and bitness decide which EA bridge DLL is needed.
JAVA_PROPS="$("$JAVA" -XshowSettings:properties -version 2>&1 | tr -d '\r')"
JAVA_VERSION="$(printf '%s\n' "$JAVA_PROPS" | sed -n 's/^ *java\.specification\.version = //p')"
JAVA_BITS="$(printf '%s\n' "$JAVA_PROPS" | sed -n 's/^ *sun\.arch\.data\.model = //p')"
[ -n "$JAVA_VERSION" ] || die "could not read the Java version from: $JAVA"
[ "${JAVA_VERSION%%.*}" -ge 21 ] 2>/dev/null || die "ShapeChange 4.0 needs Java 21 or later; $JAVA is $JAVA_VERSION"
if [ "$JAVA_BITS" = "64" ]; then DLL="SSJavaCOM64.dll"; else DLL="SSJavaCOM.dll"; fi

# Find EA's Java API folder, which holds the DLL.
if [ -z "${EA_HOME:-}" ]; then
  for d in "/cygdrive/c/Program Files/Sparx Systems/EA" "/cygdrive/c/Program Files (x86)/Sparx Systems/EA"; do
    if [ -f "$d/Java API/$DLL" ]; then EA_HOME="$d"; break; fi
  done
fi
[ -n "${EA_HOME:-}" ] || die "no EA folder with Java API/$DLL found; set EA_HOME to your EA installation folder"
EA_JAVA_API="$EA_HOME/Java API"
[ -f "$EA_JAVA_API/$DLL" ] || die "$DLL not found in $EA_JAVA_API ($JAVA_BITS-bit Java needs it)"

mkdir -p "$OUT_DIR"

echo "Java:        $JAVA ($JAVA_VERSION, $JAVA_BITS-bit)"
echo "EA Java API: $EA_JAVA_API ($DLL)"
echo "ShapeChange: $SC_HOME/$SC_JAR"
echo "Config:      $REPO_ROOT/$CONFIG"
echo

# Windows Java needs Windows paths; the config's relative paths resolve against this folder.
# shellcheck disable=SC2086  # JAVA_OPTS may hold several options
set +e
"$JAVA" $JAVA_OPTS -Dfile.encoding=UTF-8 \
  -Djava.library.path="$(cygpath -w "$EA_JAVA_API")" \
  -jar "$(cygpath -w "$SC_HOME/$SC_JAR")" \
  -c "$(cygpath -w "$REPO_ROOT/$CONFIG")" \
  "$@"
STATUS=$?
set -e

echo
echo "ShapeChange exited with status $STATUS"
echo "Log:  $REPO_ROOT/$LOG_FILE"
echo "XSDs: $REPO_ROOT/$OUT_DIR"
ls -1 "$OUT_DIR" 2>/dev/null | sed 's/^/  /' || true
exit "$STATUS"
