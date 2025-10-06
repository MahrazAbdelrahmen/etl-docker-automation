import os
import pandas as pd

# ANSI color codes
RED = "\033[0;31m"
GREEN = "\033[0;32m"
YELLOW = "\033[1;33m"
BLUE = "\033[0;34m"
MAGENTA = "\033[0;35m"
CYAN = "\033[0;36m"
NC = "\033[0m"  # No Color


def print_info(message):
    print(f"{CYAN}[INFO] {BLUE}{message}{NC}")


def print_success(message):
    print(f"{CYAN}[SUCCESS] {GREEN}✔ {message}{NC}")


def print_warning(message):
    print(f"{CYAN}[WARNING] {YELLOW}{message}{NC}")


def print_error(message):
    print(f"{CYAN}[ERROR] {RED}{message}{NC}")


def align_csv(file_path):
    print_info(f"Traitement du fichier : {file_path}")
    try:
        data = pd.read_csv(file_path)
        original_columns = data.columns.tolist()

        data = pd.read_csv(file_path, header=None)

        data = data.iloc[1:]

        if len(data) % 2 != 0:
            print_warning(
                f"Alerte : Nombre impair de lignes dans {file_path}. Ignorer la dernière ligne."
            )
            data = data.iloc[:-1]

        aligned_data = []
        for i in range(0, len(data), 2):
            key_row = data.iloc[i]
            data_row = data.iloc[i + 1]
            aligned_row = [key_row[0]] + data_row[1:].tolist()
            aligned_data.append(aligned_row)
            print_success(f"Ligne alignée ajoutée : {aligned_row}")

        aligned_df = pd.DataFrame(aligned_data, columns=original_columns)
        aligned_df.to_csv(file_path, index=False)
        print_success(f"Fichier aligné et sauvegardé : {file_path}")

    except Exception as e:
        print_error(f"Erreur lors du traitement du fichier {file_path} : {e}")


def process_directory(directory):
    print_info(f"Recherche des fichiers dans le dossier : {directory}")
    for root, _, files in os.walk(directory):
        for file in files:
            if "District" in file and file.endswith(".csv"):
                file_path = os.path.join(root, file)
                align_csv(file_path)


if __name__ == "__main__":
    directory = "./OUT"
    process_directory(directory)
    print_success("Tous les fichiers ont été traités.")
