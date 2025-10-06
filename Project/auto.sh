#!/bin/bash
set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m'

timestamp() {
	date +"%Y-%m-%d %H:%M:%S"
}

print_header() {
	echo -e "\n${MAGENTA}================================================${NC}"
	echo -e "${CYAN}[$(timestamp)] ${YELLOW}$1${NC}"
	echo -e "${MAGENTA}================================================${NC}\n"
}

print_success() {
	echo -e "${CYAN}[$(timestamp)] ${GREEN}✔ $1${NC}"
}

print_info() {
	echo -e "${CYAN}[$(timestamp)] ${BLUE}ℹ $1${NC}"
}

print_processing() {
	echo -e "${CYAN}[$(timestamp)] ${YELLOW}⚙ $1${NC}"
}

cd Project/SCRIPTS
print_header "EXÉCUTION DES SCRIPTS BASH"
print_processing "Lancement de generate_dbs.sh..."
bash ./generate_dbs.sh
print_success "Script generate_dbs.sh terminé avec succès"

cd ../TALEND_GENERATED_CODE
print_header "EXÉCUTION DES FICHIERS JAVA DE TALEND"

for dir in "$PWD"/*/; do
	print_info "Accès au répertoire: ${dir}"
	cd "${dir}"
	find . -name "*_run.sh" -type f | while read -r script; do
		print_processing "Exécution de $(basename "$script")..."
		chmod +x "$script"
		"$script"
		print_success "Script $(basename "$script") terminé avec succès"
	done
	cd ..
done

cd ..
print_header "EXÉCUTION DU SCRIPT DE CORRECTION PYTHON"
print_processing "Lancement de fix.py..."
python3 fix.py
print_success "Script fix.py terminé avec succès"

print_header "GÉNÉRATION DES GRAPHIQUES DE RAPPORT"
cd ./REPORT_DATA
print_info "Accès au répertoire des rapports"

for dir in "$PWD"/*/; do
	print_info "Traitement du répertoire: $(basename "$dir")"
	cd "$dir" || continue
	find . -name "*.py" -type f | while read -r script; do
		print_processing "Exécution de $(basename "$script")..."
		python3 "$script"
		print_success "Script $(basename "$script") terminé avec succès"
	done
	cd "$PWD"
done

cd ../../Report
print_header "GÉNÉRATION DU RAPPORT FINAL"
print_processing "Lancement de generate_report.py..."
python3 generate_report.py
print_success "Génération du rapport terminée avec succès"

print_header "DÉPLOIEMENT TERMINÉ"
print_success "Tous les processus ont été exécutés avec succès"
