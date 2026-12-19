#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

SDL2_VERSION="${SDL2_VERSION:-2.30.11}"
OUT_DIR="dist"
VERSION=""
OFFLINE=0
declare -a REQUESTED_TARGETS=()

usage() {
	cat <<'EOF'
Usage: ./scripts/build_releases.sh [options] [version]

Cross-compiles optimized (-o:speed) Notation release binaries and packages
distributable .tar.gz archives (with fonts, docs, and Windows SDL2.dll) ready
for GitHub Releases.

Targets:
  linux-x86_64, linux-arm64, macos-x86_64, macos-arm64,
  windows-x86_64, windows-arm64 (auto-enabled when supported by Odin)

Options:
  -v, --version <tag>     Release version tag (default: git describe --tags --always)
  -t, --target <os-arch>  Build only the specified target (repeatable)
  -o, --out-dir <dir>     Output directory for .tar.gz archives (default: dist)
      --offline           Do not download Windows SDL2.dll if not cached
  -h, --help              Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
	case "$1" in
	-v | --version)
		VERSION="${2:?missing value for $1}"
		shift 2
		;;
	-t | --target)
		REQUESTED_TARGETS+=("${2:?missing value for $1}")
		shift 2
		;;
	-o | --out-dir)
		OUT_DIR="${2:?missing value for $1}"
		shift 2
		;;
	--offline)
		OFFLINE=1
		shift
		;;
	-h | --help)
		usage
		exit 0
		;;
	-*)
		echo "Error: unknown option '$1'" >&2
		usage >&2
		exit 1
		;;
	*)
		if [[ -z "${VERSION}" ]]; then
			VERSION="$1"
			shift
		else
			echo "Error: unexpected argument '$1'" >&2
			usage >&2
			exit 1
		fi
		;;
	esac
done

for cmd in odin zig tar python3; do
	if ! command -v "${cmd}" >/dev/null 2>&1; then
		echo "Error: required tool '${cmd}' was not found in PATH." >&2
		exit 1
	fi
done

NM_BIN=""
for cand in llvm-nm nm; do
	if command -v "${cand}" >/dev/null 2>&1; then
		NM_BIN="${cand}"
		break
	fi
done
if [[ -z "${NM_BIN}" ]]; then
	echo "Error: neither 'llvm-nm' nor 'nm' was found in PATH." >&2
	exit 1
fi

if [[ -z "${VERSION}" ]]; then
	if git rev-parse --git-dir >/dev/null 2>&1; then
		VERSION="$(git describe --tags --always 2>/dev/null || echo "dev")"
	else
		VERSION="dev"
	fi
fi

ODIN_ROOT="$(odin root | tr -d '\r\n')"
STB_TRUETYPE_C="${ODIN_ROOT}/vendor/stb/src/stb_truetype.c"
if [[ ! -f "${STB_TRUETYPE_C}" ]]; then
	echo "Error: could not find stb_truetype.c at '${STB_TRUETYPE_C}'" >&2
	exit 1
fi

for asset in Bravura.otf liberation LICENSE README.md; do
	if [[ ! -e "${REPO_ROOT}/${asset}" ]]; then
		echo "Error: required runtime asset '${asset}' is missing from ${REPO_ROOT}" >&2
		exit 1
	fi
done

SUPPORTED_ODIN_TARGETS="$(odin build src -target:"?" 2>&1 || true)"
odin_supports_target() {
	local target="$1"
	grep -Eq "^[[:space:]]*${target}([[:space:]]|$)" <<<"${SUPPORTED_ODIN_TARGETS}"
}

ALL_TARGETS=(
	"linux-x86_64"
	"linux-arm64"
	"macos-x86_64"
	"macos-arm64"
	"windows-x86_64"
	"windows-arm64"
)

if [[ ${#REQUESTED_TARGETS[@]} -eq 0 ]]; then
	TARGETS=("${ALL_TARGETS[@]}")
else
	TARGETS=("${REQUESTED_TARGETS[@]}")
fi

mkdir -p "${OUT_DIR}"
OUT_DIR="$(cd "${OUT_DIR}" && pwd)"
CACHE_DIR="${OUT_DIR}/.cache"
mkdir -p "${CACHE_DIR}"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/notation-release.XXXXXX")"
trap 'rm -rf "${WORK_DIR}"' EXIT

generate_sdl2_stub() {
	local out_c="$1"
	shift
	python3 - "${NM_BIN}" "${out_c}" "$@" <<'PY'
import re
import subprocess
import sys

nm_bin = sys.argv[1]
out_c = sys.argv[2]
objs = sys.argv[3:]

raw = subprocess.check_output([nm_bin, "-u", *objs], text=True, errors="ignore")
syms = sorted(set(re.findall(r"(?<![A-Za-z0-9_])_?(SDL_[A-Za-z0-9_]+)\b", raw)))
if not syms:
    raise SystemExit("Error: failed to discover any SDL_* symbols from compiled objects")

with open(out_c, "w", encoding="utf-8") as f:
    f.write("#ifdef _WIN32\n#define SDL_STUB_EXPORT __declspec(dllexport)\n#else\n#define SDL_STUB_EXPORT\n#endif\n")
    for s in syms:
        f.write(f"SDL_STUB_EXPORT void {s}(void) {{}}\n")
PY
}

fetch_windows_sdl2_dll() {
	local arch="$1"
	local dst_dir="$2"
	local sdl_zip_arch=""
	case "${arch}" in
	x86_64) sdl_zip_arch="x64" ;;
	arm64)  sdl_zip_arch="arm64" ;;
	*)      return 1 ;;
	esac

	local cache_sub="${CACHE_DIR}/sdl2-${SDL2_VERSION}-win32-${sdl_zip_arch}"
	local cached_dll="${cache_sub}/SDL2.dll"
	if [[ ! -f "${cached_dll}" ]]; then
		if [[ "${OFFLINE}" -eq 1 ]]; then
			echo "  [WARN] --offline set and SDL2.dll not cached; Windows archive will omit SDL2.dll"
			return 0
		fi
		local url="https://github.com/libsdl-org/SDL/releases/download/release-${SDL2_VERSION}/SDL2-${SDL2_VERSION}-win32-${sdl_zip_arch}.zip"
		local zip_path="${CACHE_DIR}/SDL2-${SDL2_VERSION}-win32-${sdl_zip_arch}.zip"
		echo "  -> Fetching official SDL2 ${SDL2_VERSION} (${sdl_zip_arch}) from GitHub..."
		if command -v curl >/dev/null 2>&1; then
			if ! curl -fsSL --retry 2 -o "${zip_path}" "${url}"; then
				echo "  [WARN] Could not download ${url}; continuing without bundled SDL2.dll"
				return 0
			fi
		elif command -v wget >/dev/null 2>&1; then
			if ! wget -q -O "${zip_path}" "${url}"; then
				echo "  [WARN] Could not download ${url}; continuing without bundled SDL2.dll"
				return 0
			fi
		else
			echo "  [WARN] Neither curl nor wget found; continuing without bundled SDL2.dll"
			return 0
		fi
		mkdir -p "${cache_sub}"
		python3 -m zipfile -e "${zip_path}" "${cache_sub}"
	fi

	if [[ -f "${cached_dll}" ]]; then
		cp "${cached_dll}" "${dst_dir}/SDL2.dll"
		if [[ -f "${cache_sub}/README-SDL.txt" ]]; then
			cp "${cache_sub}/README-SDL.txt" "${dst_dir}/LICENSE-SDL2.txt"
		fi
	fi
}

declare -a BUILT_ARCHIVES=()
declare -a SKIPPED_TARGETS=()

echo "========================================================================"
echo "Building Notation ${VERSION} release archives (-o:speed)"
echo "  Odin : $(odin version)"
echo "  Zig  : $(zig version)"
echo "  Out  : ${OUT_DIR}"
echo "========================================================================"

for target in "${TARGETS[@]}"; do
	odin_target=""
	zig_target=""
	os_name=""
	arch_name=""
	bin_name="notation"

	case "${target}" in
	linux-x86_64)
		os_name="linux"
		arch_name="x86_64"
		odin_target="linux_amd64"
		zig_target="x86_64-linux-gnu.2.28"
		;;
	linux-arm64)
		os_name="linux"
		arch_name="arm64"
		odin_target="linux_arm64"
		zig_target="aarch64-linux-gnu.2.28"
		;;
	macos-x86_64)
		os_name="macos"
		arch_name="x86_64"
		odin_target="darwin_amd64"
		zig_target="x86_64-macos.11.0"
		;;
	macos-arm64)
		os_name="macos"
		arch_name="arm64"
		odin_target="darwin_arm64"
		zig_target="aarch64-macos.11.0"
		;;
	windows-x86_64)
		os_name="windows"
		arch_name="x86_64"
		odin_target="windows_amd64"
		zig_target="x86_64-windows-gnu"
		bin_name="notation.exe"
		;;
	windows-arm64)
		os_name="windows"
		arch_name="arm64"
		odin_target="windows_arm64"
		zig_target="aarch64-windows-gnu"
		bin_name="notation.exe"
		;;
	*)
		echo "Error: unsupported target '${target}'" >&2
		exit 1
		;;
	esac

	echo ""
	echo "[${target}]"
	if ! odin_supports_target "${odin_target}"; then
		echo "  -> Skipping ${target}: current Odin compiler does not support -target:${odin_target}"
		SKIPPED_TARGETS+=("${target} (no -target:${odin_target} in Odin)")
		continue
	fi

	t_work="${WORK_DIR}/${target}"
	obj_dir="${t_work}/obj"
	mkdir -p "${obj_dir}"

	obj_ext="o"
	if [[ "${os_name}" == "windows" ]]; then
		obj_ext="obj"
	fi
	odin_obj_base="${obj_dir}/notation.${obj_ext}"

	echo "  -> Compiling Odin (-o:speed -target:${odin_target})..."
	odin build src \
		-o:speed \
		-target:"${odin_target}" \
		-build-mode:obj \
		-out:"${odin_obj_base}"

	shopt -s nullglob
	odin_objs=("${obj_dir}"/notation*.${obj_ext})
	shopt -u nullglob
	if [[ ${#odin_objs[@]} -eq 0 ]]; then
		echo "Error: Odin emitted no object files for ${target}" >&2
		exit 1
	fi

	stb_obj="${t_work}/stb_truetype.${obj_ext}"
	zig cc -target "${zig_target}" -O3 -fno-sanitize=undefined -c "${STB_TRUETYPE_C}" -o "${stb_obj}"

	sdl_stub_c="${t_work}/sdl2_stub.c"
	generate_sdl2_stub "${sdl_stub_c}" "${odin_objs[@]}"

	bundle_name="notation-${VERSION}-${os_name}-${arch_name}"
	stage_dir="${t_work}/stage/${bundle_name}"
	mkdir -p "${stage_dir}/liberation"
	out_bin="${stage_dir}/${bin_name}"

	echo "  -> Linking ${bin_name} with zig cc (${zig_target})..."
	case "${os_name}" in
	linux)
		sdl_stub_so="${t_work}/libSDL2.so"
		zig cc -target "${zig_target}" -shared -Wl,-soname,libSDL2-2.0.so.0 "${sdl_stub_c}" -o "${sdl_stub_so}"
		zig cc -target "${zig_target}" \
			"${odin_objs[@]}" \
			"${stb_obj}" \
			"${sdl_stub_so}" \
			-lm -lc -lpthread -ldl \
			-Wl,-s \
			-Wl,-rpath,\$ORIGIN \
			-o "${out_bin}"
		chmod 755 "${out_bin}"
		;;
	macos)
		sdl_stub_dylib="${t_work}/libSDL2-2.0.0.dylib"
		zig cc -target "${zig_target}" \
			-dynamiclib \
			-install_name @rpath/libSDL2-2.0.0.dylib \
			"${sdl_stub_c}" \
			-o "${sdl_stub_dylib}"
		zig cc -target "${zig_target}" \
			"${odin_objs[@]}" \
			"${stb_obj}" \
			"${sdl_stub_dylib}" \
			-Wl,-dead_strip \
			-Wl,-rpath,@executable_path \
			-Wl,-rpath,/opt/homebrew/lib \
			-Wl,-rpath,/usr/local/lib \
			-Wl,-rpath,/opt/local/lib \
			-o "${out_bin}"
		chmod 755 "${out_bin}"
		;;
	windows)
		win_shim_c="${t_work}/win_shim.c"
		win_shim_obj="${t_work}/win_shim.obj"
		cat >"${win_shim_c}" <<'EOF'
int _fltused = 0;
#ifdef __x86_64__
void ___chkstk_ms(void);
__attribute__((naked)) void __chkstk(void) {
	__asm__ volatile("jmp ___chkstk_ms");
}
#endif
EOF
		zig cc -target "${zig_target}" -O3 -c "${win_shim_c}" -o "${win_shim_obj}"

		sdl_implib="${t_work}/libSDL2.dll.a"
		sdl_stub_dll="${t_work}/SDL2.dll"
		zig cc -target "${zig_target}" \
			-shared \
			"${sdl_stub_c}" \
			-Wl,--out-implib,"${sdl_implib}" \
			-o "${sdl_stub_dll}"

		zig cc -target "${zig_target}" \
			-municode \
			-Wl,--subsystem,windows \
			-Wl,-s \
			"${odin_objs[@]}" \
			"${stb_obj}" \
			"${win_shim_obj}" \
			"${sdl_implib}" \
			-lbcrypt -lntdll -lshell32 -lkernel32 \
			-o "${out_bin}"

		fetch_windows_sdl2_dll "${arch_name}" "${stage_dir}"
		;;
	esac

	cp "${REPO_ROOT}/Bravura.otf" "${stage_dir}/Bravura.otf"
	cp "${REPO_ROOT}"/liberation/*.ttf "${stage_dir}/liberation/"
	cp "${REPO_ROOT}/LICENSE" "${stage_dir}/LICENSE"
	cp "${REPO_ROOT}/README.md" "${stage_dir}/README.md"

	archive_file="${bundle_name}.tar.gz"
	archive_path="${OUT_DIR}/${archive_file}"
	rm -f "${archive_path}"
	tar -C "${t_work}/stage" -czf "${archive_path}" "${bundle_name}"
	echo "  -> Packaged ${OUT_DIR}/${archive_file}"
	BUILT_ARCHIVES+=("${archive_file}")
done

if [[ ${#BUILT_ARCHIVES[@]} -gt 0 ]]; then
	(
		cd "${OUT_DIR}"
		sha256sum "${BUILT_ARCHIVES[@]}" >SHA256SUMS.txt
	)
fi

echo ""
echo "========================================================================"
echo "Release build complete: ${#BUILT_ARCHIVES[@]} archive(s) in ${OUT_DIR}"
for a in "${BUILT_ARCHIVES[@]}"; do
	printf "  - %s\n" "${a}"
done
if [[ ${#BUILT_ARCHIVES[@]} -gt 0 ]]; then
	echo "  - SHA256SUMS.txt"
fi
if [[ ${#SKIPPED_TARGETS[@]} -gt 0 ]]; then
	echo "Skipped:"
	for s in "${SKIPPED_TARGETS[@]}"; do
		printf "  - %s\n" "${s}"
	done
fi
echo "========================================================================"
