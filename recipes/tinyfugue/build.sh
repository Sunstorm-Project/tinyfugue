PKG_CODE="SSTtf"
VERSION="5.0b8"
URL="https://sourceforge.net/projects/tinyfugue/files/tinyfugue/5.0%20beta%208/tf-50b8.tar.gz/download"
SHA256="3750a114cf947b1e3d71cecbe258cb830c39f3186c369e368d4662de9c50d989"

build_tinyfugue() {
    banner "Building: tinyfugue ${VERSION}"
    local dest="${STAGING}/tinyfugue"
    rm -rf "$dest" "${WORK}/tf-50b8"

    ensure_deps tinyfugue

    download "${URL}" "${SOURCES}/tf-50b8.tar.gz"
    verify_sha256 "${SOURCES}/tf-50b8.tar.gz" "${SHA256}"
    cd "$WORK" && tar xf "${SOURCES}/tf-50b8.tar.gz"

    cd "${WORK}/tf-50b8"

    log "  Configuring tinyfugue..."
    source_sst_cache
    ./configure --prefix="${PREFIX}" \
        --host="${TARGET}" \
        --build="${BUILD}" \
        CC="${CC}" \
        CPPFLAGS="${COMMON_CPPFLAGS}" \
        CFLAGS="${COMMON_CFLAGS} -fcommon" \
        LDFLAGS="${COMMON_LDFLAGS}" \
        LIBS="${COMMON_LIBS}" \
        > "${LOGS}/tinyfugue-configure.log" 2>&1 \
    || { log "  tinyfugue configure FAILED:"; tail -30 "${LOGS}/tinyfugue-configure.log"; return 1; }

    # Tinyfugue's Makefile invokes pcre with hardcoded CFLAGS='-O', bypassing
    # our flags.  Patch the src/Makefile to include --sysroot in the pcre build.
    # pcre's Makefile invokes CC directly without CPPFLAGS, so include paths
    # must be folded into CFLAGS here (make has no separate CPPFLAGS concept).
    sed -i "s|CFLAGS='-O'|CFLAGS='${COMMON_CFLAGS} ${COMMON_CPPFLAGS} -fcommon'|" src/Makefile

    # pcre's dftables must run on the build host to generate chartables.c.
    # Cross-compiling it produces a SPARC binary that can't execute on Linux.
    # Build dftables with the host compiler, generate chartables.c, then
    # neuter the Makefile rule so make doesn't try to regenerate it.
    log "  Generating pcre chartables with host compiler..."
    gcc -o src/pcre-2.08/dftables -O src/pcre-2.08/dftables.c
    (cd src/pcre-2.08 && ./dftables > chartables.c)
    sed -i 's|^\(chartables.c\):.*|\1:|' src/pcre-2.08/Makefile

    # makehelp is also cross-compiled but must run on the host to generate
    # tf-help.idx.  Build it with the host compiler, replace the SPARC binary.
    log "  Building makehelp with host compiler..."
    gcc -o src/makehelp -O src/makehelp.c

    log "  Building tinyfugue..."
    logged_make "${LOGS}/tinyfugue-make.log" -j1

    # tinyfugue's install doesn't support DESTDIR — it installs directly to
    # $prefix.  Create the prefix tree under our staging dir and override.
    log "  Installing tinyfugue..."
    mkdir -p "${dest}${PREFIX}/bin" "${dest}${PREFIX}/share"
    logged_make "${LOGS}/tinyfugue-install.log" install \
        prefix="${dest}${PREFIX}" \
        TF_LIBDIR="${dest}${PREFIX}/share/tf-lib"

    pkg_staging "${PKG_CODE}" "${VERSION}" "${dest}" "${PACKAGES_DIR}/tinyfugue"
}
