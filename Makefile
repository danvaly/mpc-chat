.PHONY: build test clean resolve lint

# Build the Swift package
build:
	swift build -v

# Run all tests in parallel
test:
	swift test -v --parallel

# Build in release mode
release:
	swift build -c release -v

# Clean build artifacts
clean:
	swift package clean
	rm -rf .build

# Resolve package dependencies
resolve:
	swift package resolve

# Lint with swift-format (if available)
lint:
	@if command -v swift-format > /dev/null 2>&1; then \
		swift-format lint --recursive Sources/ Tests/ --strict; \
	else \
		echo "swift-format not installed. Install via: brew install swift-format"; \
	fi

# Show package structure
describe:
	swift package describe

# Run only protocol tests
test-protocol:
	swift test --filter MeshProtocolTests

# Run only relay engine tests
test-relay:
	swift test --filter RelayEngineTests

# Run only message store tests
test-store:
	swift test --filter MessageStoreTests
