#!/bin/bash
# Description:
# Ce script automatise la creation et le remplissage d'une base de donnees pour une region.
# Il genère des entrees valides pour les tables Region, District, Client, Affaire et autres.
# De plus, il inclut des declencheurs de base pour la validation et la mise à jour.
#
# Utilisation :
# ./script.sh <region_number> <region_name> <region_code>
#   start PostgresSQL: pg_ctl start -D "C:\Program Files\PostgreSQL\16\data"
# Paramètres :
# - region_number : Le numero de la region à ajouter.
# - region_name : Le nom de la region à ajouter.
# - region_code : Le code unique de la region.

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

print_error() {
    echo -e "${RED}[$(timestamp)] ${RED}🚩 $1${NC}"
}

print_processing() {
    echo -e "${CYAN}[$(timestamp)] ${YELLOW}⚙ $1${NC}"
}

declare -i region_number=$1
declare region_name=$2
region_name=$(printf "%q" "$region_name")
declare region_code=$3

ls /var/local/
if pgrep -l postgres >/dev/null; then
    print_info "PostgreSQL is running."
else
    print_error "PostgreSQL is NOT running."
fi

if [[ -z "$region_number" || -z "$region_name" || -z "$region_code" ]]; then
    print_error "Erreur : paramètres d'entree manquants."
    print_info "Usage: ./script.sh <region_number> <region_name> <region_code>"
    exit 1
fi

if ! [[ "$region_number" =~ ^[0-9]+$ ]]; then
    print_error "Erreur : region_number doit être un entier positif."
    print_info "Usage: ./script.sh <region_number> <region_name> <region_code>"
    exit 1
fi

if ! [[ "$region_name" =~ ^[a-zA-Z]+$ ]]; then
    print_error "Erreur : region_name doit contenir uniquement des caractères alphabetiques."
    print_info "Usage: ./script.sh <region_number> <region_name> <region_code>"
    exit 1
fi

if ! [[ "$region_code" =~ ^[0-9]+$ ]]; then
    print_error "Erreur : le code de region doit être numerique"
    print_info "Usage: ./script.sh <region_number> <region_name> <region_code>"
    exit 1
fi

#--------------------------------------------------------ENV VARS-----------------------------------------------------------------------
HOST="database"
PORT="5432"
USER="postgres"
PASSWORD="user"
DB_NAME="${region_name}_${region_code}_db"
DB_NAME=$(echo "$DB_NAME" | tr '[:upper:]' '[:lower:]')
echo $DB_NAME
export PGPASSWORD=$PASSWORD

#-------------------------------------------------------------------------------------------------------------------------------

#--------------------------------------------------------Constants-----------------------------------------------------------------------
DISTRICT_NUMBER_PER_REGION=5
ENTREPRISE_NUMBER=10
CLIENTS_NUMBER=100
AFFAIRES_NUMBER=200
DISTRICT_CODE_START=$region_code

#-------------------------------------------------------------------------------------------------------------------------------

#--------------------------------------------------------File Paths----------------------------------------------------------------------
DISTRICT_NAMES_LIST_FILE="../Data/District/district_names.csv"
ENTREPRISE_NAMES_LIST_FILE="../Data/Entreprise/entreprise_names.csv"
CLIENT_FIRST_NAMES_FILE="../Data/Client/first_names.csv"
CLIENT_LAST_NAMES_FILE="../Data/Client/last_names.csv"
ADDRESS_NAMES_FILE="../Data/Client/address.csv"
#-------------------------------------------------------------------------------------------------------------------------------

for file in "$DISTRICT_NAMES_LIST_FILE" "$ENTREPRISE_NAMES_LIST_FILE" "$CLIENT_FIRST_NAMES_FILE" "$CLIENT_LAST_NAMES_FILE" "$ADDRESS_NAMES_FILE"; do
    if [[ ! -f "$file" ]]; then
        print_error "$file non trouve!"
        exit 1
    fi
    if [[ ! -r "$file" ]]; then
        print_error "$file existe mais n'a pas d'autorisation de lecture. Verifiez les autorisations du fichier."
        exit 1
    fi
done

# Fonction pour generer un numero de telephone valide
generate_valid_phone_number() {
    local phone_number="0$(shuf -e 49 27 29 32 33 34 49 25 26 37 43 46 26 27 34 36 48 39 48 38 37 31 45 35 41 49 29 35 24 38 49 46 32 37 43 5 6 7 | shuf -n 1)$(shuf -i 1000000-9999999 -n 1)"
    echo "$phone_number"
}

# Fonction pour generer une adresse valide
generate_valid_address() {
    local address=$(shuf -n 1 $ADDRESS_NAMES_FILE)
    echo "$address"
}

# Fonction permettant de generer un NIN (numero d'identification national) valide
generate_valid_NIN() {
    local nin=$(shuf -i 100000000000000000-999999999999999999 -n 1)
    echo "$nin"
}

escape_sql() {
    local input="$1"
    input=$(echo "$input" | sed "s/'//g")
    input=$(echo "$input" | sed "s/\\//\\\\/g")
    echo "$input"
}

# Fonction permettant de generer un nom complet (prenom + nom)
generate_full_name() {
    local first_name=$(shuf -n 1 $CLIENT_FIRST_NAMES_FILE) $(printf "%q" "$region_name")
    first_name=$(escape_sql "$first_name")
    local last_name=$(shuf -n 1 $CLIENT_LAST_NAMES_FILE)
    last_name=$(escape_sql "$last_name")
    echo "$first_name $last_name"

}

# Fonction permettant de generer un code affaire unique
generate_code_affaire() {
    local district_code=$1
    local anne_creation=$2
    local sequential_number=$(printf "%04d" $3)
    echo "${district_code}${anne_creation}${sequential_number}"
}

# Fonction permettant de generer une annee coherente entre 2022 et 2023
generate_anne_creation() {
    local start_year=2022
    local end_year=2023
    echo "$((RANDOM % (end_year - start_year + 1) + start_year))"
}
echo
print_info "Checking connection..."
echo
MAX_RETRIES=10
RETRY_DELAY=5
attempt=0
flag=1

while ((attempt < MAX_RETRIES)); do
    psql -h "$HOST" -p "$PORT" -U "$USER" -c '\q' >/dev/null 2>&1

    if [[ $? -eq 0 ]]; then
        print_success "Connexion réussie."
        break
    fi

    ((attempt++))
    print_error "La tentative $attempt a échoué. Nouvelle tentative dans $RETRY_DELAY secondes..."
    sleep $RETRY_DELAY
done

if ((attempt == MAX_RETRIES)); then
    print_error "Erreur : échec de connexion à la base de données après $MAX_RETRIES tentatives."
fi

psql -h "$HOST" -p "$PORT" -U "$USER" -c "DROP DATABASE IF EXISTS ${DB_NAME};" >/dev/null 2>&1 || {
    print_error "Erreur : echec de la suppression de la base de donnees."
    exit 1
}

psql -h "$HOST" -p "$PORT" -U "$USER" -c "CREATE DATABASE ${DB_NAME};" >/dev/null 2>&1 || {
    print_error "Erreur : echec de la creation de la base de donnees."
    exit 1
}

psql -h "$HOST" -p "$PORT" -U "$USER" -c "DROP DATABASE IF EXISTS output_db;" >/dev/null 2>&1 || {
    print_error "Erreur : echec de la suppression de la base de donnees."
    exit 1
}

psql -h "$HOST" -p "$PORT" -U "$USER" -c "CREATE DATABASE output_db;" >/dev/null 2>&1 || {
    print_error "Erreur : echec de la creation de la base de donnees."
    exit 1
}

print_success "Database ${DB_NAME} created successfully."
print_header "EXÉCUTION...."
echo >"../FILES/${DB_NAME}.sql"
SQL_FILE="../FILES/${DB_NAME}.sql"

cat <<EOF >"$SQL_FILE"
\l
\c ${DB_NAME}

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

CREATE TABLE Region (
    region_id INT PRIMARY KEY NOT NULL,
    nom_region VARCHAR(100) NOT NULL,
    code_region INT NOT NULL UNIQUE
);

INSERT INTO Region (region_id, nom_region, code_region)
VALUES (${region_number}, '${region_name}', ${region_code});

CREATE TABLE Status_Affaire (
    status_id INT PRIMARY KEY NOT NULL,
    nom_status VARCHAR(50) NOT NULL
);

INSERT INTO Status_Affaire (status_id, nom_status)
VALUES
(1, 'en attente d’etude'),
(2, 'en attente de paiement de la facture'),
(3, 'en attente de selection de l’entreprise'),
(4, 'en attente de realisation'),
(5, 'en attente de mise en service'),
(6, 'classee'),
(7, 'annulee');

CREATE TABLE District (
    district_id INT NOT NULL UNIQUE,
    nom_district VARCHAR(100) NOT NULL,
    region_id INT NOT NULL,
    FOREIGN KEY (region_id) REFERENCES Region(region_id),
    PRIMARY KEY (district_id, region_id)
);

CREATE TABLE Client (
    client_id INT PRIMARY KEY NOT NULL,
    code_client CHAR(18) NOT NULL UNIQUE,
    nom VARCHAR(100) NOT NULL,
    address VARCHAR(255) NOT NULL,
    numero_telephone VARCHAR(15) NOT NULL
);

CREATE TABLE Affaire (
    affaire_id INT PRIMARY KEY NOT NULL,
    client_id INT NOT NULL,
    status_id INT NOT NULL DEFAULT 1,
    code_affaire VARCHAR NOT NULL,
    district_id INT NOT NULL,
    date_creation DATE NOT NULL,
    date_etude DATE NULL,
    date_annulation DATE NULL,
    motif_annulation VARCHAR(255) NULL,
    date_d_achèvement DATE NULL,
    date_de_mise_en_service DATE NULL,

    FOREIGN KEY (client_id) REFERENCES Client(client_id),
    FOREIGN KEY (status_id) REFERENCES Status_Affaire(status_id),
    FOREIGN KEY (district_id) REFERENCES District(district_id)
);

CREATE TYPE status_facture AS ENUM ('non paye', 'paye');

CREATE TABLE Facture (
    facture_id VARCHAR PRIMARY KEY NOT NULL,
    affaire_id INT NOT NULL,
    date_emission DATE NOT NULL,
    date_echeance DATE NOT NULL,
    date_paiement DATE NULL,
    montant DECIMAL(10, 2) NOT NULL,
    status status_facture,

    FOREIGN KEY (affaire_id) REFERENCES Affaire(affaire_id)
);

CREATE TABLE Entreprise (
    entreprise_id INT PRIMARY KEY NOT NULL,
    nom_entreprise VARCHAR(100) NOT NULL
);

CREATE TABLE Remboursement (
    remboursement_id INT PRIMARY KEY NOT NULL,
    facture_id VARCHAR NOT NULL,
    date_remboursement DATE NOT NULL,
    montant DECIMAL(10, 2) NOT NULL,
    FOREIGN KEY (facture_id) REFERENCES Facture(facture_id)
);

CREATE TYPE status_selection AS ENUM ('selectionne', 'non reussi');

CREATE TABLE Appel_Offre (
    numero UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    affaire_id INT REFERENCES Affaire(affaire_id),
    entreprise_id INT REFERENCES Entreprise(entreprise_id),
    date_selection DATE NULL,
    status status_selection NOT NULL,
    date_echec DATE NULL
);

CREATE OR REPLACE FUNCTION prevent_finalized_modification()
RETURNS TRIGGER AS \$\$
BEGIN
   IF OLD.status_id = 6 THEN
     RETURN OLD;
   END IF;
   RETURN NEW;
END;
\$\$ LANGUAGE plpgsql;

CREATE TRIGGER trg_prevent_finalized_modification
AFTER DELETE OR UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION prevent_finalized_modification();

CREATE OR REPLACE FUNCTION update_status_after_selection()
RETURNS TRIGGER AS \$\$
BEGIN
   IF NEW.status_id = 3 THEN
      UPDATE Affaire SET status_id = 4 WHERE affaire_id = NEW.affaire_id;
   END IF;
   RETURN NEW;
END;
\$\$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_status_after_selection
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION update_status_after_selection();

CREATE OR REPLACE FUNCTION validate_cancellation_motive()
RETURNS TRIGGER AS \$\$
BEGIN
   IF NEW.status_id = 7 AND NEW.motif_annulation IS NULL THEN
      RAISE EXCEPTION 'Lannulation doit avoir un motif valablen';
   END IF;
   RETURN NEW;
END;
\$\$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_cancellation_motive
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION validate_cancellation_motive();



CREATE OR REPLACE FUNCTION validate_affaire_dates()
RETURNS TRIGGER AS \$\$
BEGIN
   IF NEW.date_etude IS NOT NULL AND EXISTS (
      SELECT 1
      FROM Facture
      WHERE affaire_id = NEW.affaire_id
        AND date_emission IS NOT NULL
        AND NEW.date_etude > (SELECT date_emission FROM Facture WHERE affaire_id = NEW.affaire_id)
   ) THEN
      RAISE EXCEPTION 'La date de létude doit être antérieure à la date démission de la facture';
   END IF;

   IF NEW.date_d_achèvement IS NOT NULL AND NEW.date_d_achèvement > NEW.date_de_mise_en_service THEN
      RAISE EXCEPTION 'La date dachèvement du projet doit être antérieure à la date de mise en service';
   END IF;
   RETURN NEW;
END;
\$\$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_affaire_dates
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION validate_affaire_dates();

CREATE OR REPLACE FUNCTION validate_facture_dates()
RETURNS TRIGGER AS \$\$
BEGIN
   IF NEW.date_emission IS NOT NULL AND NEW.date_emission > NEW.date_paiement THEN
      RAISE EXCEPTION 'La date démission de la facture doit être antérieure à la date de paiement';
   END IF;

   RETURN NEW;
END;
\$\$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_facture_dates
AFTER UPDATE ON Facture
FOR EACH ROW
EXECUTE FUNCTION validate_facture_dates();




CREATE OR REPLACE FUNCTION validate_state_transition()
RETURNS TRIGGER AS \$\$
BEGIN
   IF NEW.status_id = 6 AND NEW.date_de_mise_en_service IS NULL THEN
      RAISE EXCEPTION 'Affaire % ne peut pas être classé avant la mise en service', NEW.affaire_id;
   END IF;
   RETURN NEW;
END;
\$\$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_state_transition
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION validate_state_transition();

CREATE OR REPLACE FUNCTION update_status_after_commissioning()
RETURNS TRIGGER AS \$\$
BEGIN
   IF NEW.date_de_mise_en_service  IS NOT NULL  AND OLD.date_de_mise_en_service IS NULL THEN
      UPDATE Affaire SET status_id = 6 WHERE affaire_id = NEW.affaire_id;
   END IF;
   RETURN NEW;
END;
\$\$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_status_after_commissioning
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION update_status_after_commissioning();

CREATE OR REPLACE FUNCTION update_status_after_completion()
RETURNS TRIGGER AS \$\$
BEGIN
   IF NEW.date_d_achèvement IS NOT NULL AND NEW.status_id != 5 THEN
      IF OLD.status_id != 5 THEN
         UPDATE Affaire
         SET status_id = 5
         WHERE affaire_id = NEW.affaire_id
         AND status_id != 5;
      END IF;
   END IF;
   RETURN NEW;
END;
\$\$ LANGUAGE plpgsql;


CREATE TRIGGER trg_update_status_after_completion
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION update_status_after_completion();

CREATE OR REPLACE FUNCTION cancel_on_failed_bidding()
RETURNS TRIGGER AS \$\$
BEGIN
   IF NEW.status_id = 3 AND NEW.date_etude IS NULL THEN
      UPDATE Affaire SET status_id = 7 WHERE affaire_id = NEW.affaire_id;
   END IF;
   RETURN NEW;
END;
\$\$ LANGUAGE plpgsql;

CREATE TRIGGER trg_cancel_on_failed_bidding
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION cancel_on_failed_bidding();

--TO DO : CHANGE CURRENT DATE TO A COHERENT DATE, TO BE DONE LATER.
--PROBLEM : THE TRIGGER DOES NOT EVEN WORK, observed by generated data
CREATE OR REPLACE FUNCTION update_status_after_payment()
RETURNS TRIGGER AS \$\$
BEGIN
   IF NEW.status = 'paye' THEN
      UPDATE Affaire SET date_d_achèvement = NEW.date_paiement + interval '2 days' WHERE affaire_id = NEW.affaire_id;
   END IF;
   RETURN NEW;
END;
\$\$ LANGUAGE plpgsql;

----------------------------------------------------------------------------

-- THIS TRIGGER IS TO BE REMOVED WHEN FILLING THE DATA BASE! IT WILL GENERATE 100% DEAD LINE PASSED INVOICE!
CREATE TRIGGER trg_update_status_after_payment
AFTER UPDATE ON Facture
FOR EACH ROW
EXECUTE FUNCTION update_status_after_payment();

----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION cancel_if_not_paid_on_time()
RETURNS TRIGGER AS \$\$
BEGIN
   IF NEW.date_paiement IS NULL AND   age(NEW.date_echeance, NEW.date_echeance) > INTERVAL '1 month' THEN
      UPDATE Affaire SET status_id = 7 WHERE affaire_id = NEW.affaire_id;
   END IF;
   RETURN NEW;
END;
\$\$ LANGUAGE plpgsql;



CREATE TRIGGER trg_cancel_if_not_paid
AFTER UPDATE ON Facture
FOR EACH ROW
EXECUTE FUNCTION cancel_if_not_paid_on_time();



CREATE OR REPLACE FUNCTION validate_phone_number()
RETURNS TRIGGER AS \$\$
BEGIN

   IF NEW.numero_telephone !~ '^((049)|(027)|(029)|(036)|(048)|(031)|(032)|(033)|(034)|(025)|(026)|(037)|(043)|(046)|(038)|(039)|(041)|(045)|(035)|(024)|(05)|(06)|(07))[0-9]{6,7}$' THEN
      RAISE EXCEPTION 'Format de numéro de téléphone invalide pour le client %', NEW.numero_telephone;
   END IF;
   RETURN NEW;
END;
\$\$ LANGUAGE plpgsql;


CREATE TRIGGER trg_validate_phone_number
AFTER INSERT OR UPDATE ON Client
FOR EACH ROW
EXECUTE FUNCTION validate_phone_number();


CREATE OR REPLACE FUNCTION generate_code_affaire(district_code INT, creation_year INT, sequence_number INT)
RETURNS VARCHAR AS \$\$
BEGIN
    RETURN LPAD(district_code::TEXT, 3, '0') || TO_CHAR(creation_year, 'YYYY') || LPAD(sequence_number::TEXT, 4, '0');
END;
\$\$ LANGUAGE plpgsql;


EOF

for ((i = 0; i < $DISTRICT_NUMBER_PER_REGION; i++)); do
    district_code=$(printf "%06d" $((DISTRICT_CODE_START + i + 1)))
    district_name=$(shuf -n 1 $DISTRICT_NAMES_LIST_FILE)
    echo "INSERT INTO District (district_id, nom_district, region_id) VALUES ($district_code, '$district_name', $region_number);" >>"$SQL_FILE"
done

for ((i = 0; i < $ENTREPRISE_NUMBER; i++)); do
    entreprise_name=$(shuf -n 1 $ENTREPRISE_NAMES_LIST_FILE)
    echo "INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES ($((i + 1)), '$entreprise_name');" >>"$SQL_FILE"
done

for ((i = 0; i < $CLIENTS_NUMBER; i++)); do

    full_name=$(generate_full_name)
    address=$(generate_valid_address)
    phone_number=$(generate_valid_phone_number)
    nin=$(generate_valid_NIN)
    print_info " ---> CLIENT NUMERO $i | NIN $nin"
    echo "INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES ($((i + 1)), '$nin', '$full_name', '$address', '$phone_number');" >>"$SQL_FILE"
done
echo -e "${GREEN}"🔍------------------------------------------------------------------"${NC}"
for ((i = 0; i < $AFFAIRES_NUMBER; i++)); do
    print_info " ---> Affqire NUMERO $i"
    client_id=$((RANDOM % CLIENTS_NUMBER + 1))
    district_id=$(printf "%06d" $((DISTRICT_CODE_START + RANDOM % DISTRICT_NUMBER_PER_REGION + 1)))
    print_info " district id = $district_id"
    anne_creation=$(generate_anne_creation)
    sequence_number=$i
    code_affaire=$(generate_code_affaire $district_id $anne_creation $sequence_number)

    date_creation=$(date -d "${anne_creation}-01-01 +$((RANDOM % 365)) days" '+%Y-%m-%d')
    affaire_id=$i

    echo "INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (${affaire_id}, ${client_id}, 1, ${district_id}, '${date_creation}', '${code_affaire}');" >>"$SQL_FILE"

    etude_success=$((RANDOM % 2))
    if [ $etude_success -eq 1 ]; then

        date_etude=$(date -d "$date_creation +$((RANDOM % 100 + 1)) days" '+%Y-%m-%d')
        echo "UPDATE Affaire SET status_id = 2, date_etude = '${date_etude}' WHERE affaire_id = ${affaire_id};" >>"$SQL_FILE"

        date_emission=$(date -d "${date_etude} +$((RANDOM % 10 + 1)) days" '+%Y-%m-%d')
        remboursement_amount=$((RANDOM % 50000000000000 + 1))
        facture_id="'${client_id}_${affaire_id}'"
        date_echeance=$(date -d "${date_emission} +1 month" '+%Y-%m-%d')

        echo "INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES (${facture_id}, ${affaire_id}, '${date_emission}', '${date_echeance}', '${remboursement_amount}', 'non paye');" >>"$SQL_FILE"

        paiement_success=$((RANDOM % 2))
        if [ $paiement_success -eq 1 ]; then
            date_paiement=$(date -d "${date_emission} +$((RANDOM % 10 + 1)) days" '+%Y-%m-%d')
            entreprise_id=$((RANDOM % ENTREPRISE_NUMBER + 1))
            echo "UPDATE Affaire SET status_id = 3 WHERE affaire_id = ${affaire_id};" >>"$SQL_FILE"
            echo "UPDATE Facture SET status = 'paye', date_paiement = '${date_paiement}' WHERE facture_id = ${facture_id};" >>"$SQL_FILE"

            appel_offre_success=$((RANDOM % 2))
            if [ $appel_offre_success -eq 1 ]; then
                entreprise_id=$((RANDOM % ENTREPRISE_NUMBER + 1))
                date_d_achevement="$(date -d "${date_paiement} +$((RANDOM % 40 + 21)) days" '+%Y-%m-%d')"
                date_de_selection="$(date -d "${date_d_achevement} -$((RANDOM % 20 + 1)) days" '+%Y-%m-%d')"
                echo "UPDATE Affaire SET status_id = 4, date_d_achèvement = '${date_d_achevement}' WHERE affaire_id = ${affaire_id};" >>"$SQL_FILE"
                echo "INSERT INTO Appel_Offre (affaire_id, entreprise_id, date_selection, status, date_echec)
    VALUES (${affaire_id}, ${entreprise_id}, '${date_de_selection}', 'selectionne', NULL);" >>"$SQL_FILE"

                mise_en_service_success=$((RANDOM % 2))
                if [ $mise_en_service_success -eq 1 ]; then
                    date_de_mise_en_service=$(date -d "${date_d_achevement} + $((RANDOM % 5 + 1)) days" '+%Y-%m-%d')
                    echo "UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '${date_de_mise_en_service}' WHERE affaire_id = ${affaire_id};" >>"$SQL_FILE"

                    echo "UPDATE Affaire SET status_id = 6 WHERE affaire_id = ${affaire_id};" >>"$SQL_FILE"
                else
                    date_annulation=$(date -d "${date_d_achevement} + $((RANDOM % 5 + 1)) days" '+%Y-%m-%d')
                    echo "UPDATE Affaire SET status_id = 7, date_annulation = '${date_annulation}', motif_annulation = 'réalisation ratée' WHERE affaire_id = ${affaire_id};" >>"$SQL_FILE"
                fi
            else
                date_annulation=$(date -d "${date_paiement} + $((RANDOM % 5 + 1)) days" '+%Y-%m-%d')
                date_remboursement=$(date -d "${date_annulation} +$((RANDOM % 5 + 1)) days" '+%Y-%m-%d')
                echo "UPDATE Affaire SET status_id = 7, date_annulation = '${date_annulation}', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = ${affaire_id};" >>"$SQL_FILE"
                echo "INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (${affaire_id}, ${facture_id}, '${date_remboursement}', '${remboursement_amount}');" >>"$SQL_FILE"
            fi
        else
            date_echec=$(date -d "${date_emission} +$((RANDOM % 10 + 1)) days" '+%Y-%m-%d')
            echo "UPDATE Affaire SET status_id = 7, date_annulation = '${date_echec}', motif_annulation = 'non paiement coté client' WHERE affaire_id = ${affaire_id};" >>"$SQL_FILE"
            echo "INSERT INTO  Appel_Offre (affaire_id, date_selection, status, date_echec)
                    VALUES ( ${affaire_id}, NULL, 'non reussi', '${date_echec}');" >>"$SQL_FILE"
        fi
    else
        date_etude=$(date -d "$date_creation +$((RANDOM % 60 + 1)) days" '+%Y-%m-%d')
        date_annulation=$(date -d "$date_etude +$((RANDOM % 200 + 1)) days" '+%Y-%m-%d')
        echo "UPDATE Affaire SET status_id = 7, date_annulation = '${date_annulation}', date_etude = '${date_etude}',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = ${affaire_id};" >>"$SQL_FILE"
    fi
done

psql -h "$HOST" -p "$PORT" -U "$USER" -f "$SQL_FILE"

print_header "FIN CREATION DB"
