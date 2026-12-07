# Harp build commands

# Default recipe - show available commands
default:
    @just --list

# Build all Rust crates
build:
    cargo build --release

# Run all tests
test:
    cargo test

# Run every test binary even when an earlier one fails
test-all:
    cargo test --workspace --no-fail-fast

# Build and test everything
all: build test build-python build-wasm
    @echo "All builds complete"

# === CLI ===

# Build CLI
build-cli:
    cargo build --release -p harp-cli

# Build CLI with UPX compression (requires upx)
build-cli-compressed: build-cli
    mkdir -p dist
    cp target/release/harp dist/harp
    upx --best --lzma dist/harp
    @echo "Before/After:"
    @ls -lh target/release/harp dist/harp

# Install CLI locally
install-cli:
    cargo install --path crates/harp-cli

# Run harp
run:
    @cargo run --release -p harp-cli --quiet

# === Python ===

# Build Python bindings (requires maturin)
build-python:
    cd crates/harp-python && maturin build --release

# Build and install Python bindings in current environment
install-python:
    cd crates/harp-python && maturin develop --release

# Install Python wheel with uv into .venv
install-python-uv: build-python
    [ -d .venv ] || uv venv --python 3.13
    uv pip install target/wheels/harp_names-*.whl --force-reinstall

# Test Python bindings: build the one abi3 wheel, then install it in a throwaway
# env and run pytest on each CPython it must serve (the same wheel, unrebuilt)
test-python:
    rm -rf target/python-test-wheel
    cd crates/harp-python && maturin build --release --out ../../target/python-test-wheel
    ls target/python-test-wheel/harp_names-*-cp39-abi3-*.whl
    for py in 3.13 3.14; do \
        uv run --isolated --no-project --python $py --reinstall-package harp-names --with pytest --with target/python-test-wheel/harp_names-*.whl pytest crates/harp-python/tests -q || exit 1; \
    done

# === Go ===

# Build WASM core for Go bindings (WASI target)
build-wasm-core:
    cargo build --release -p harp-wasm-core --target wasm32-wasip1
    cp target/wasm32-wasip1/release/harp_wasm_core.wasm bindings/go/

# Build FFI library for Go
build-ffi:
    cargo build --release -p harp-ffi

# Test Go bindings (requires WASM core built first)
test-go: build-wasm-core
    cd bindings/go && go test -v

# === TypeScript/WASM ===

# Build WASM bindings (requires wasm-pack)
build-wasm:
    wasm-pack build crates/harp-wasm --target web --out-dir ../../bindings/typescript/pkg

# Build WASM for Node.js
build-wasm-node:
    wasm-pack build crates/harp-wasm --target nodejs --out-dir ../../bindings/typescript/pkg-node

# Test WASM bindings
test-wasm: build-wasm
    cd bindings/typescript && node --experimental-wasm-modules test.mjs

# === Container Builds (Podman) ===

# Build Rust library in container (includes UPX compression)
container-rust:
    podman-compose run --rm rust

# Build Python wheel in container
container-python:
    podman-compose run --rm python

# Build and test Go bindings in container
container-go:
    podman-compose run --rm go

# Build and test WASM in container
container-wasm:
    podman-compose run --rm wasm

# Build CLI container image
container-cli:
    podman-compose build cli

# Build all in containers
container-all: container-rust container-python container-go container-wasm container-cli
    @echo "All container builds complete"

# === Development ===

# Format all code
fmt:
    cargo fmt

# Run clippy
lint:
    cargo clippy --all-targets --all-features -- -D warnings

# Check everything compiles
check:
    cargo check --all-targets

# Clean all build artifacts
clean:
    cargo clean
    rm -rf bindings/typescript/pkg bindings/typescript/pkg-node
    rm -rf crates/harp-ffi/include
    rm -rf dist

# === CI ===

# Run all checks (for CI)
ci: fmt lint test
    @echo "CI checks passed"

# === Publishing ===

# Publish harp-core to crates.io
publish-crate:
    cargo publish -p harp-core

# Publish all crates to crates.io (in order)
publish-crates:
    cargo publish -p harp-core
    @sleep 30  # Wait for crates.io to index
    cargo publish -p harp-ffi
    cargo publish -p harp-cli

# Dry run publish to crates.io
publish-crate-dry:
    cargo publish -p harp-core --dry-run

# Publish Python wheel to PyPI (requires maturin and MATURIN_PYPI_TOKEN)
publish-python:
    cd crates/harp-python && maturin publish

# Dry run Python publish
publish-python-dry:
    cd crates/harp-python && maturin build --release

# Publish WASM to npm (requires npm login)
publish-npm: build-wasm
    cd bindings/typescript && npm publish --access public

# Dry run npm publish
publish-npm-dry: build-wasm
    cd bindings/typescript && npm pack

# Tag a release (e.g., just tag v0.1.0)
tag VERSION:
    git tag -a {{VERSION}} -m "Release {{VERSION}}"
    git push origin {{VERSION}}

# Wire lefthook.yml into .git/hooks (once per clone; worktrees share it).
hooks-install:
    lefthook install
