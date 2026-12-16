#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p .build
if [[ ! -f Shared/LocalDemo.swift ]]; then
    cat > Shared/LocalDemo.swift <<'SWIFT'
import Foundation
extension Market {
    static let email="preview@example.invalid"
    static let demoVerifier=UUID().uuidString
}
SWIFT
fi
