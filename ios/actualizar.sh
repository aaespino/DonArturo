#!/bin/sh
# Copia la app (index.html) al proyecto de iPhone, con las fórmulas incluidas para que funcionen sin conexión.
cd "$(dirname "$0")" && sed 's#<script async src="https://cdnjs[^"]*tex-svg.js">#<script async src="tex-svg.js">#' ../index.html > DonRicardo/index.html
