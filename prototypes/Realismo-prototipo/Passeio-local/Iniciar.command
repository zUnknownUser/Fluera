#!/bin/zsh
set -e
cd -- "$(dirname -- "$0")/.."
echo "Compilando o passeio local..."
swiftc -swift-version 5 Passeio-local/CenaTerrace.swift Passeio-local/Navegacao.swift Passeio-local/main.swift -o Passeio-local/Passeio
Passeio-local/Passeio --self-test
exec Passeio-local/Passeio
