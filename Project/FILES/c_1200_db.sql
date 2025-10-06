\l
\c c_1200_db

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

CREATE TABLE Region (
    region_id INT PRIMARY KEY NOT NULL,
    nom_region VARCHAR(100) NOT NULL,
    code_region INT NOT NULL UNIQUE
);

INSERT INTO Region (region_id, nom_region, code_region)
VALUES (3, 'C', 1200);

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
RETURNS TRIGGER AS $$
BEGIN
   IF OLD.status_id = 6 THEN
     RETURN OLD;
   END IF;
   RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_prevent_finalized_modification
AFTER DELETE OR UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION prevent_finalized_modification();

CREATE OR REPLACE FUNCTION update_status_after_selection()
RETURNS TRIGGER AS $$
BEGIN
   IF NEW.status_id = 3 THEN
      UPDATE Affaire SET status_id = 4 WHERE affaire_id = NEW.affaire_id;
   END IF;
   RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_status_after_selection
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION update_status_after_selection();

CREATE OR REPLACE FUNCTION validate_cancellation_motive()
RETURNS TRIGGER AS $$
BEGIN
   IF NEW.status_id = 7 AND NEW.motif_annulation IS NULL THEN
      RAISE EXCEPTION 'Lannulation doit avoir un motif valablen';
   END IF;
   RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_cancellation_motive
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION validate_cancellation_motive();



CREATE OR REPLACE FUNCTION validate_affaire_dates()
RETURNS TRIGGER AS $$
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
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_affaire_dates
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION validate_affaire_dates();

CREATE OR REPLACE FUNCTION validate_facture_dates()
RETURNS TRIGGER AS $$
BEGIN
   IF NEW.date_emission IS NOT NULL AND NEW.date_emission > NEW.date_paiement THEN
      RAISE EXCEPTION 'La date démission de la facture doit être antérieure à la date de paiement';
   END IF;

   RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_facture_dates
AFTER UPDATE ON Facture
FOR EACH ROW
EXECUTE FUNCTION validate_facture_dates();




CREATE OR REPLACE FUNCTION validate_state_transition()
RETURNS TRIGGER AS $$
BEGIN
   IF NEW.status_id = 6 AND NEW.date_de_mise_en_service IS NULL THEN
      RAISE EXCEPTION 'Affaire % ne peut pas être classé avant la mise en service', NEW.affaire_id;
   END IF;
   RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_state_transition
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION validate_state_transition();

CREATE OR REPLACE FUNCTION update_status_after_commissioning()
RETURNS TRIGGER AS $$
BEGIN
   IF NEW.date_de_mise_en_service  IS NOT NULL  AND OLD.date_de_mise_en_service IS NULL THEN
      UPDATE Affaire SET status_id = 6 WHERE affaire_id = NEW.affaire_id;
   END IF;
   RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_status_after_commissioning
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION update_status_after_commissioning();

CREATE OR REPLACE FUNCTION update_status_after_completion()
RETURNS TRIGGER AS $$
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
$$ LANGUAGE plpgsql;


CREATE TRIGGER trg_update_status_after_completion
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION update_status_after_completion();

CREATE OR REPLACE FUNCTION cancel_on_failed_bidding()
RETURNS TRIGGER AS $$
BEGIN
   IF NEW.status_id = 3 AND NEW.date_etude IS NULL THEN
      UPDATE Affaire SET status_id = 7 WHERE affaire_id = NEW.affaire_id;
   END IF;
   RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_cancel_on_failed_bidding
AFTER UPDATE ON Affaire
FOR EACH ROW
EXECUTE FUNCTION cancel_on_failed_bidding();

--TO DO : CHANGE CURRENT DATE TO A COHERENT DATE, TO BE DONE LATER.
--PROBLEM : THE TRIGGER DOES NOT EVEN WORK, observed by generated data
CREATE OR REPLACE FUNCTION update_status_after_payment()
RETURNS TRIGGER AS $$
BEGIN
   IF NEW.status = 'paye' THEN
      UPDATE Affaire SET date_d_achèvement = NEW.date_paiement + interval '2 days' WHERE affaire_id = NEW.affaire_id;
   END IF;
   RETURN NEW;
END;
$$ LANGUAGE plpgsql;

----------------------------------------------------------------------------

-- THIS TRIGGER IS TO BE REMOVED WHEN FILLING THE DATA BASE! IT WILL GENERATE 100% DEAD LINE PASSED INVOICE!
CREATE TRIGGER trg_update_status_after_payment
AFTER UPDATE ON Facture
FOR EACH ROW
EXECUTE FUNCTION update_status_after_payment();

----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION cancel_if_not_paid_on_time()
RETURNS TRIGGER AS $$
BEGIN
   IF NEW.date_paiement IS NULL AND   age(NEW.date_echeance, NEW.date_echeance) > INTERVAL '1 month' THEN
      UPDATE Affaire SET status_id = 7 WHERE affaire_id = NEW.affaire_id;
   END IF;
   RETURN NEW;
END;
$$ LANGUAGE plpgsql;



CREATE TRIGGER trg_cancel_if_not_paid
AFTER UPDATE ON Facture
FOR EACH ROW
EXECUTE FUNCTION cancel_if_not_paid_on_time();



CREATE OR REPLACE FUNCTION validate_phone_number()
RETURNS TRIGGER AS $$
BEGIN

   IF NEW.numero_telephone !~ '^((049)|(027)|(029)|(036)|(048)|(031)|(032)|(033)|(034)|(025)|(026)|(037)|(043)|(046)|(038)|(039)|(041)|(045)|(035)|(024)|(05)|(06)|(07))[0-9]{6,7}$' THEN
      RAISE EXCEPTION 'Format de numéro de téléphone invalide pour le client %', NEW.numero_telephone;
   END IF;
   RETURN NEW;
END;
$$ LANGUAGE plpgsql;


CREATE TRIGGER trg_validate_phone_number
AFTER INSERT OR UPDATE ON Client
FOR EACH ROW
EXECUTE FUNCTION validate_phone_number();


CREATE OR REPLACE FUNCTION generate_code_affaire(district_code INT, creation_year INT, sequence_number INT)
RETURNS VARCHAR AS $$
BEGIN
    RETURN LPAD(district_code::TEXT, 3, '0') || TO_CHAR(creation_year, 'YYYY') || LPAD(sequence_number::TEXT, 4, '0');
END;
$$ LANGUAGE plpgsql;


INSERT INTO District (district_id, nom_district, region_id) VALUES (001201, 'Foughala', 3);
INSERT INTO District (district_id, nom_district, region_id) VALUES (001202, 'Oggaz', 3);
INSERT INTO District (district_id, nom_district, region_id) VALUES (001203, 'Krakda', 3);
INSERT INTO District (district_id, nom_district, region_id) VALUES (001204, 'Beni Bahdel', 3);
INSERT INTO District (district_id, nom_district, region_id) VALUES (001205, 'El Fedjoudj Boughrara Sa', 3);
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (1, 'Cremin-Sanford');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (2, 'Cremin-Sanford');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (3, 'Kunze LLC');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (4, 'Bednar-Skiles');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (5, '"Crooks, Bergnaum and Moore"');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (6, 'Rutherford-Bergstrom');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (7, 'Daugherty Group');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (8, 'Hessel-Ledner');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (9, 'Halvorson Group');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (10, 'Ortiz-Rowe');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (1, '450801487144352368', 'Adamiak Edouard', 'Bellaa', '0291904505');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (2, '454968940284105171', 'Hurlestone Boycey', 'Ouyoun El Assafir', '0388513258');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (3, '238307096524732915', 'Curness Genny', 'Guerdjoum', '0335154974');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (4, '751301879900627629', 'Thaller Yancey', 'Aflou', '0321963351');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (5, '712444430708995070', 'Lowy Becka', 'Mouzaia', '0498857519');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (0, 1, 1, 001205, '2022-05-12', '00120520220000');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-09' WHERE affaire_id = 0;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('1_0', 0, '2022-06-17', '2022-07-17', '5754', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-25', motif_annulation = 'non paiement coté client' WHERE affaire_id = 0;
INSERT INTO  Appel_Offre (affaire_id, date_selection, status, date_echec)
                    VALUES ( 0, NULL, 'non reussi', '2022-06-25');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (1, 5, 1, 001202, '2023-03-13', '00120220230001');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-25' WHERE affaire_id = 1;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('5_1', 1, '2023-03-31', '2023-05-01', '19601', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 1;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-02' WHERE facture_id = '5_1';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-04', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 1;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (1, '5_1', '2023-04-06', '19601');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (2, 1, 1, 001203, '2022-09-06', '00120320220002');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-30' WHERE affaire_id = 2;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('1_2', 2, '2022-12-04', '2023-01-04', '3925', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 2;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-05' WHERE facture_id = '1_2';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-01-02' WHERE affaire_id = 2;
INSERT INTO Appel_Offre (affaire_id, entreprise_id, date_selection, status, date_echec)
    VALUES (2, 6, '2022-12-22', 'selectionne', NULL);
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-06', motif_annulation = 'réalisation ratée' WHERE affaire_id = 2;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (3, 3, 1, 001202, '2022-08-02', '00120220220003');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-31' WHERE affaire_id = 3;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('3_3', 3, '2022-09-05', '2022-10-05', '24470', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-06', motif_annulation = 'non paiement coté client' WHERE affaire_id = 3;
INSERT INTO  Appel_Offre (affaire_id, date_selection, status, date_echec)
                    VALUES ( 3, NULL, 'non reussi', '2022-09-06');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (4, 1, 1, 001204, '2023-05-25', '00120420230004');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-02' WHERE affaire_id = 4;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('1_4', 4, '2023-06-07', '2023-07-07', '6344', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-15', motif_annulation = 'non paiement coté client' WHERE affaire_id = 4;
INSERT INTO  Appel_Offre (affaire_id, date_selection, status, date_echec)
                    VALUES ( 4, NULL, 'non reussi', '2023-06-15');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (5, 1, 1, 001201, '2022-02-23', '00120120220005');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-04', date_etude = '2022-04-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 5;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (6, 3, 1, 001205, '2023-08-29', '00120520230006');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-20', date_etude = '2023-10-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 6;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (7, 1, 1, 001204, '2023-10-02', '00120420230007');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-03', date_etude = '2023-11-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 7;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (8, 5, 1, 001201, '2022-02-06', '00120120220008');
UPDATE Affaire SET status_id = 2, date_etude = '2022-02-10' WHERE affaire_id = 8;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('5_8', 8, '2022-02-18', '2022-03-18', '28775', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-02-23', motif_annulation = 'non paiement coté client' WHERE affaire_id = 8;
INSERT INTO  Appel_Offre (affaire_id, date_selection, status, date_echec)
                    VALUES ( 8, NULL, 'non reussi', '2022-02-23');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (9, 3, 1, 001203, '2022-10-14', '00120320220009');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-01' WHERE affaire_id = 9;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('3_9', 9, '2023-01-04', '2023-02-04', '29500', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 9;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-10' WHERE facture_id = '3_9';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-02-11' WHERE affaire_id = 9;
INSERT INTO Appel_Offre (affaire_id, entreprise_id, date_selection, status, date_echec)
    VALUES (9, 2, '2023-01-22', 'selectionne', NULL);
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-02-14' WHERE affaire_id = 9;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 9;
