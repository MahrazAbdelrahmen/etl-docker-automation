\l
\c b_3240_db


CREATE TABLE Region (
    region_id INT PRIMARY KEY NOT NULL,
    nom_region VARCHAR(100) NOT NULL,
    code_region INT NOT NULL UNIQUE
);

INSERT INTO Region (region_id, nom_region, code_region)
VALUES (2, 'B', 3240);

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
    code_district INT NOT NULL UNIQUE,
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
    numero INT PRIMARY KEY,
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
         AND status_id != 5;  -- Ensure no unnecessary updates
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

CREATE OR REPLACE FUNCTION update_status_after_payment()
RETURNS TRIGGER AS $$
BEGIN
   IF NEW.status = 'paye' THEN
      UPDATE Affaire SET date_d_achèvement = CURRENT_DATE WHERE affaire_id = NEW.affaire_id;
   END IF;
   RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_status_after_payment
AFTER UPDATE ON Facture
FOR EACH ROW
EXECUTE FUNCTION update_status_after_payment();

CREATE OR REPLACE FUNCTION cancel_if_not_paid_on_time()
RETURNS TRIGGER AS $$
BEGIN
   IF NEW.date_paiement IS NULL AND NEW.date_echeance < CURRENT_DATE THEN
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


INSERT INTO District (district_id, nom_district, code_district, region_id) VALUES (1, 'Tolga', 003241, 2);
INSERT INTO District (district_id, nom_district, code_district, region_id) VALUES (2, 'Taghzout', 003242, 2);
INSERT INTO District (district_id, nom_district, code_district, region_id) VALUES (3, 'Taouzianat', 003243, 2);
INSERT INTO District (district_id, nom_district, code_district, region_id) VALUES (4, 'Sidi Bouzid', 003244, 2);
INSERT INTO District (district_id, nom_district, code_district, region_id) VALUES (5, 'Dar Yaghmoracen', 003245, 2);
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (1, 'Kutch-Terry');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (2, '"Crooks, Bergnaum and Moore"');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (3, 'Gerlach-Lowe');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (4, 'Little-Jacobi');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (5, 'Bogan-Schaden');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (6, 'Stiedemann Inc');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (7, 'Dickens LLC');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (8, 'Schowalter LLC');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (9, 'Aufderhar LLC');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (10, 'Bogan-Schaden');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (1, '590762962752699874', 'Segge Larissa', 'Oum Laadham', '0463957809');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (2, '888064664767767285', 'Scalera Donelle', 'Tamzoura', '0352013964');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (3, '235412040888617161', 'Fillimore Dewitt', 'Youssoufia', '0359677447');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (4, '741064371767164080', 'Santo Rowney', 'Slim', '0247150833');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (5, '670899910379365797', 'Lakenton Diannne', 'Djemaa Beni Habibi', '0276480783');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (6, '144044261037177658', 'Andrieu Harriott', 'Ain Larbi', '0342895487');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (7, '849479114871979033', 'Limbert Crichton', 'Sidi-Embarek', '0374226659');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (8, '234291885289396091', 'Cristofano Brigitta', 'Oued Chaaba', '0367959971');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (9, '549182242875045737', 'McSparran Blane', 'Guidjel', '0488344265');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (10, '428303425937677778', 'Lanphier Madlen', 'Sebaa', '0376610347');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (11, '999755211387648631', 'De Matteis Cara', 'Foum Toub', '0386241328');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (12, '625233776978473329', 'Garvill Sheryl', 'Lahmar', '0358114220');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (13, '960024157928795619', 'Shire Denney', 'Tamtert', '0329738926');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (14, '989602165527452611', 'Raoux Deny', 'Ouled Hedadj', '0383969876');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (15, '379167192488543211', 'Gooderridge Ruthie', 'Beni-Douala', '0273487969');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (16, '138615012733343584', 'Olivey Harwell', 'Tebessa', '067847604');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (17, '989742255527579782', 'Benterman Fedora', 'Dra El Caid', '0373938418');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (18, '928614479771816309', 'Click Michael', 'Ain-Torki', '0264228668');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (19, '941940456137375598', 'Langwade Libby', 'El Ouldja', '0348833965');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (20, '501714713244127246', 'Ellerington Edouard', 'Reghaia', '0349722133');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (21, '342274695615244863', 'Southcomb Kenn', 'Ouled Zouai', '0486757107');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (22, '677914985466517351', 'Barhems Dorthea', 'Ain Azel', '0389595843');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (23, '815256858536827268', 'Berrey Magdaia', 'Msila', '0436407951');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (24, '647141322745911363', 'Sergean Solomon', 'El Haoudane', '0267754779');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (25, '322838602030385264', 'Knightly Adolphe', 'Aflou', '0345144225');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (26, '593248558495494617', 'Jacquemet Teresita', 'Ain Soltane', '0317852164');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (27, '695964333958168027', 'Clabburn Inna', 'Hassi El Euch', '0438233074');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (28, '124050061518025986', 'Aspinal Natka', 'Ain Romana', '0274101324');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (29, '777347512788677148', 'MacParlan Linea', 'El-Hakimia', '064196180');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (30, '499360216639600908', 'Urwin Charline', 'Sidi Mhamed', '0263142772');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (31, '574622276511491237', 'Horstead Lock', 'Tafraoui', '0329724370');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (32, '907753893937422827', 'Dossit Correy', 'El-Amra', '0439705802');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (33, '818069273217473353', 'Castello Wendye', 'Hussein Dey', '0261608552');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (34, '923652214977729392', 'Berkeley Evanne', 'Ain Makhlouf', '0267722131');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (35, '989035714220353272', 'Santostefano. Lulita', 'Bouati Mahmoud', '0254896448');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (36, '267034923677658583', 'Hamman Brit', 'Djendel Saadi Mohamed', '0258677349');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (37, '965855091898092377', 'Dando Buffy', 'Aghbalou', '0329158942');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (38, '995216284194855980', 'Flarity Brenda', 'Zeribet El Oued', '0372436605');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (39, '899132140821498861', 'Gooderridge Nonna', 'Sidi Abdelli', '0495704214');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (40, '298114785808589550', 'Sidnell Cyrillus', 'Bou Saada', '0499033133');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (41, '385789902698329876', 'McQuilliam Doretta', 'Raml Souk', '0392504640');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (42, '848326999967171880', 'Dami Tracy', 'Zenata', '0249133601');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (43, '978383989989492415', 'Mertsching Ewen', 'Ain-Benian', '0463066632');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (44, '888784643027910104', 'Wasling Pet', 'Tizi-Nberber', '066354685');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (45, '972301826184544180', 'Horstead Theressa', 'Sidi Safi', '0494111132');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (46, '699249253113985738', 'Marshal Walsh', 'Ouled Mansour', '0293966260');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (47, '240385651870470800', 'Blasius Elsbeth', 'Fornaka', '0263257955');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (48, '993722037953068327', 'Sibery Case', 'Ngoussa', '0322559924');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (49, '554679880831420536', 'Metcalf Gabriella', 'El Fedjoudj Boughrara Sa', '0269859542');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (50, '373251257749642107', 'Slate Hussein', 'Ouldja Boulbalout', '0245863608');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (51, '774402154506499668', 'Shire Josefa', 'El Braya', '0435003746');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (52, '661590951726308617', 'Corris Cherye', 'Sefiane', '0269565681');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (53, '386066066165850487', 'Evers Lynde', 'Setif', '0328265975');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (54, '596728008758205804', 'Kingcott Ivette', 'Kaous', '0344707332');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (55, '481172278161839555', 'Foxworthy Camila', 'Guenzet', '0373357992');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (56, '994783382587410357', 'Caffrey Peirce', 'Bendjarah', '0399344640');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (57, '517567774438257350', 'Galia Adolphe', 'Bouskene', '064693014');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (58, '235600080207677981', 'Pringuer Bud', 'Oudjana', '0451377236');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (59, '593496149252657995', 'Gadie Baxy', 'Ras El Miad', '0488357312');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (60, '407822047209168806', 'Scyner Luci', 'Serdj-El-Ghoul', '0435456240');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (61, '508903454311733806', 'Boniface Ernesta', 'Abou El Hassane', '0461649393');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (62, '614537918386625685', 'Goldster Dulcinea', 'Seggana', '0416905215');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (63, '165533229938268142', 'Bohling Denney', 'Hadjret Ennous', '0353901098');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (64, '813520287673847275', 'Hambers Shara', 'Tadjena', '0372210576');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (65, '350223156396694954', 'Conerding Leroy', 'Akbil', '0357658452');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (66, '776167569317400485', 'Kenrack Marylee', 'Sedrata', '0264072327');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (67, '489099985156078880', 'Ghiroldi Clemence', 'Ouled Aouf', '0378304961');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (68, '902537307201580361', 'Pidgley Ladonna', 'Stidia', '0252393658');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (69, '952950515036207804', 'Downs John', 'M Doukal', '0371453340');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (70, '932864741080883977', 'Hiddy Padriac', 'Fouka', '0251151988');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (71, '477631570481574367', 'Rewcastle Herbie', 'Deldoul', '079452276');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (72, '269710898948648082', 'Sinkinson Nichol', 'Beni Dergoun', '0483807641');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (73, '293324286508975109', 'Heinert Ryun', 'Tlemcen', '0273392849');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (74, '164609462011081873', 'Cloney Terrell', 'Zaouiet Kounta', '0372447598');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (75, '505259930379862285', 'Godball Alden', 'Douar El Maa', '0326184421');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (76, '666137665376748086', 'Filipczynski Jo-ann', 'Beni-Yenni', '0242280638');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (77, '908272112097379130', 'Clive Wanda', 'Sidi Mhamed Benaouda', '0265359986');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (78, '932612449114054218', 'McGinley Amberly', 'Beni-Douala', '0461087823');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (79, '948550137202504179', 'Clynmans Kai', 'Ain Salah', '0376012603');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (80, '678648849820519650', 'Knightly Cele', 'Arzew', '0355543312');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (81, '954444669683296150', 'Capinetti Ettie', 'Brezina', '0324200659');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (82, '168961892044763482', 'Carlsen Theobald', 'Safel El Ouiden', '0488586805');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (83, '123719506784574607', 'Gawthrop Delcine', 'Drean', '0376688967');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (84, '796364099072457153', 'Sieghart Bunny', 'Bougtoub', '0248721476');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (85, '831138289446544357', 'Nagle Berta', 'Ain Yagout', '0357337035');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (86, '895957964871936210', 'McNee Christian', 'Robbah', '0433376793');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (87, '675450566485524124', 'Dobbyn Jermayne', 'Bedrabine El Mokrani', '0364259532');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (88, '270260266511754434', 'Caffery Bartolomeo', 'Oued El Kheir', '0298982213');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (89, '180601015318492244', 'Cotterrill Marquita', 'Froha', '0459482737');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (90, '307428312008042768', 'Santry Ettie', 'Beni Lahcene', '0434240023');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (91, '938867269492109920', 'Ahern Vivyanne', 'Benian', '0499941727');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (92, '589590485746047906', 'Doget Cele', 'Akabli', '0293442190');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (93, '191548747043038832', 'Kettlestringes Berthe', 'Aghlal', '055595062');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (94, '118162585610415480', 'Kunze Dom', 'Chelalet El Adhaoura', '0326917131');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (95, '344560416964504445', 'Basey Boycey', 'Timezrit', '0355513494');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (96, '166576595957174277', 'Olander Ewen', 'Oued Zhour', '0382802340');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (97, '131571491219303983', 'Nagle Lay', 'Ain El Melh', '0337726637');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (98, '606016446285401460', 'Mahony Alejandrina', 'Berrihane', '0264386669');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (99, '956506806980627977', 'Veldstra Abdo', 'Iboudrarene', '0373643899');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (100, '519238314334566168', 'Crowder Elliott', 'El Bordj', '0376427059');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (101, '568076407902587810', 'DeAth Merrel', 'Mahdia', '0454383119');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (102, '606174685245770806', 'Veldstra Rutledge', 'Sidi Laadjel', '0291897264');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (103, '969079553869880820', 'Pedder Rich', 'Zeboudja', '0372347898');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (104, '564387549416765688', 'Dannatt Heall', 'El Ouata', '055428478');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (105, '353985067351899639', 'Ingamells Keefe', 'Hamadia', '0438817765');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (106, '775392340737190486', 'Scalera Moyna', 'Ain Merane', '0482857088');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (107, '990841016886698625', 'Le Gall Kai', 'Tafraout', '0491365646');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (108, '147259896350572209', 'Irvin Francisca', 'Kouinine', '0374795901');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (109, '113607427978442593', 'Baldi Jorie', 'Mekhadma', '0275314979');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (110, '174532180393167665', 'Attock Fairleigh', 'Terrai Bainen', '0268670797');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (111, '266455159787892835', 'McAlees Broderic', 'Tixter', '0488772060');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (112, '958527182271070060', 'Bagott Natty', 'Dar Chioukh', '0439921682');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (113, '164534773096462090', 'Nagle Rutledge', 'Sidi Abdelmoumene', '0354389288');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (114, '654948721773193623', 'Dionisetto Gilberta', 'Had Sahary', '0485576224');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (115, '130425617348642050', 'Murphy Fabio', 'Chemini', '0487099374');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (116, '897575740360426178', 'Lettuce Natka', 'El Kerma', '0492007619');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (117, '715137454871536802', 'Blincoe Ron', 'Gdyel', '0324796450');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (118, '275199852138320513', 'Etchingham Pammy', 'Bedjene', '0376957428');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (119, '884981486217812206', 'Claye Dulcy', 'Settara', '0275292599');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (120, '220281090040054580', 'Anderbrugge Xaviera', 'Ifigha', '0261083126');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (121, '796367149187764523', 'Brooksbie Gavan', 'Tizi Nbechar', '0332602522');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (122, '200758662799181317', 'Work Calida', 'Sidi Tiffour', '0321645262');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (123, '157016797249139478', 'Blucher Ali', 'El Fedjoudj Boughrara Sa', '0359065497');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (124, '371995616315339294', 'MacGorman Dorita', 'Hammam Debagh', '0431377235');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (125, '380907634338913897', 'Suggate Dukie', 'Naciria', '0269252239');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (126, '397228505594341840', 'Joiris Hirsch', 'Still', '0263698861');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (127, '499861819810880687', 'Thornton Josepha', 'Djebahia', '077361241');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (128, '276070180032772127', 'Wilshere Tiena', 'Taya', '0329107290');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (129, '620961079655283084', 'Ferentz Graeme', 'Tichy', '0358559039');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (130, '200294437365208893', 'Peatman Amberly', 'Ouled Gacem', '0389888888');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (131, '495901323284206103', 'Anderbrugge Flo', 'Hassi El Ghella', '0268710146');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (132, '751258647554095267', 'Rayner Cristina', 'Bab El Assa', '0355078218');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (133, '427888049782915861', 'Marcus Tiffie', 'Boucaid', '0438396581');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (134, '108677607152695219', 'Walsom Bone', 'Ain Djasser', '0312634859');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (135, '802428002549465974', 'Sieghart Lola', 'Sidi Boumediene', '0432352642');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (136, '356495404012821245', 'Costain Brietta', 'Moghrar', '0492273795');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (137, '564706595836004669', 'Benterman Hanna', 'Nadorah', '0332787507');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (138, '415865129843954821', 'Mawson Hettie', 'Ain El Arbaa', '058944960');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (139, '785773885029957725', 'Girkins El', 'Es Senia', '0491156082');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (140, '333856049244102649', 'Raoux John', 'Khettouti Sed-El-Jir', '0488898641');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (141, '535346212554146378', 'Dorsay Nari', 'Chaiba', '0356722559');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (142, '780034392119904347', 'Magarrell Erinn', 'Ait Bouaddou', '0485756794');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (143, '120894032961391274', 'Crossfield Denney', 'Rouissat', '0314709407');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (144, '949348815994605556', 'Aitken Wye', 'Bouzeghaia', '0481518195');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (145, '601981931072280344', 'Brach Happy', 'Hadjadj', '0261694250');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (146, '101563277027220397', 'Gilgryst Brigitta', 'Bir Bouhouche', '0345657680');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (147, '339755437327987128', 'Smiz Kit', 'Tolga', '0344704822');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (148, '195211857172164196', 'Springtorpe Carlyn', 'Tarik-Ibn-Ziad', '0296815831');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (149, '635553148829038183', 'Warnock Wanda', 'Beni-Ikhlef', '0277172617');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (150, '376534491569381996', 'Jahner Kitti', 'Tolga', '0266240074');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (151, '930461533374442884', 'Portman Kelila', 'Ridane', '055844319');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (152, '975620122306236957', 'Wedgwood Cointon', 'Moussadek', '0387582350');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (153, '801769952325611558', 'Nannoni Alys', 'Tamest', '0379954301');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (154, '739506928344940450', 'Duckitt Dorothee', 'Tadjrouna', '0438242081');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (155, '382162787651754116', 'Tooker Irita', 'El Bordj', '0463962333');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (156, '722344216958114184', 'Jupp Benjie', 'Tichy', '0374261650');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (157, '817317648921428142', 'Santo Israel', 'Bouteldja', '0294889851');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (158, '504173534155528490', 'Jarley Zollie', 'Oued Kebrit', '0346401850');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (159, '402132801845330545', 'How to preserve Ashien', 'El Hadjab', '0262020108');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (160, '310478102826670180', 'Nangle Arnuad', 'Souidania', '0324207981');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (161, '493786963611738817', 'Barhems Lyell', 'Oued-Rhiou', '0346082344');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (162, '955535579294073359', 'Ovesen Cyrillus', 'Lahlef', '0269949158');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (163, '794699812233481075', 'Hardison Bud', 'Bouda', '0326622389');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (164, '512482008146337129', 'Doget Winnie', 'El Ghomri', '0268696094');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (165, '809731361671848413', 'Costain Dulci', 'Maacem', '0489805929');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (166, '299603773491350237', 'Lintot Rozamond', 'Ouled Addouane', '0378823810');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (167, '826274319412873569', 'Pencost Deny', 'Ain-Zaouia', '0334505312');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (168, '470689189766989602', 'Olander Jermayne', 'Merouana', '0322906479');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (169, '480387727210940731', 'Batterson Perry', 'Ath Mansour', '0485462152');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (170, '949170812137839211', 'Ivanishchev Lynde', 'Djendel', '0291515683');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (171, '490214053005531554', 'Clunie Ariella', 'Miliana', '0315494850');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (172, '971802272275146038', 'Harte Toby', 'Bou Hamdane', '0378407712');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (173, '843524798536820806', 'Heed Heda', 'El Harmilia', '0378136766');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (174, '743627114298415017', 'Britney Scotti', 'Sidi Lahcene', '0469080252');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (175, '637747784519733076', 'Markie Anson', 'Tessala', '0276277878');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (176, '630649104629372186', 'Cucinotta Roseann', 'Mascara', '0381935527');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (177, '866638842696380525', 'Pevreal Martainn', 'Oued Taria', '0356082968');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (178, '239051793356722834', 'Pinsent Felita', 'Maamora', '0469727750');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (179, '997550286352297284', 'Sunderland Wandis', 'Serghine', '0265522612');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (180, '289617618200447724', 'Klulisek Lisa', 'Tamellahet', '0391352560');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (181, '141901481912302884', 'Lamort Maureene', 'Ghardaia', '0396699820');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (182, '183077265455655247', 'Cowp Brooke', 'El Alia', '0368265882');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (183, '784293865636908227', 'Flanaghan Bunny', 'Ain Mlila', '078240238');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (184, '966767783911862382', 'Brooksbie Lin', 'Ouled Rechache', '0494999024');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (185, '160962523892627194', 'Font Hill', 'Sfisef', '0318182615');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (186, '185911818741563262', 'Peatman Elwira', 'Ksar Bellezma', '0498261241');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (187, '821340121916045411', 'Walton Kit', 'Beni Zentis', '0433355060');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (188, '712925911270011210', 'Kempe Solomon', 'Khemis-Miliana', '0493041021');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (189, '595674387041241161', 'Yankin Ibrahim', 'Ibn Ziad', '0251716321');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (190, '175980532802136059', 'McDermid Tony', 'Ouldja Boulbalout', '0249206763');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (191, '528764477474680379', 'Goldster Julina', 'Ouled Habbaba', '0353932770');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (192, '658212709498594237', 'Marple Hannie', 'El Ghicha', '0418202651');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (193, '199370964454551249', 'Aveyard Ailey', 'Sidi Zahar', '0435856861');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (194, '277008677207106125', 'Duckitt Edee', 'Tachouda', '0253070561');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (195, '900632468407233353', 'Jime Nehemiah', 'Hammam-Righa', '0318921597');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (196, '757329366642659278', 'McDonnell Jecho', 'Ait-Chafaa', '0362365629');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (197, '760935946655341081', 'Girkins Felizio', 'Medjez Amar', '0345759532');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (198, '327566302732677588', 'Dumingos Shelden', 'Still', '067304743');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (199, '206375523731414225', 'Heed Fern', 'El Meridj', '051187981');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (200, '367921964964715072', 'Cromly Francine', 'Hassi Bounif', '0258848590');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (201, '808859155131392632', 'Heinert Stirling', 'Ouzellaguen', '0435658370');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (202, '496239701704089406', 'Longfoot Kriste', 'Maaouia', '0349825469');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (203, '536807950591975233', 'Ewert Glenna', 'Sidi Ben Yebka', '0386764773');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (204, '210741411017344993', 'Marshal Katrina', 'Draa Esmar', '0486011294');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (205, '132497995844886143', 'Gulliford Shena', 'Bayadha', '0341431023');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (206, '880893021332616487', 'Saffe Ruggiero', 'El Ghedir', '0327424535');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (207, '175218276321689217', 'Pedder Anson', 'Iferhounene', '063444877');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (208, '355366207877420869', 'Goneau Cherye', 'El Kantara', '0497528172');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (209, '276277980119618802', 'McAlees Lauren', 'Ain Babouche', '0439282822');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (210, '972315260125600067', 'Redler Lucky', 'Brezina', '0432476011');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (211, '727155021185883181', 'McAlees Maximilian', 'El Mhir', '0358879415');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (212, '553810054940511028', 'Santry Camila', 'Bouderbala', '0455672548');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (213, '621473038078895335', 'Walton Keely', 'Oued  Djer', '0279227571');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (214, '625755769958966538', 'Mawson Mabel', 'Djidiouia', '0263692368');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (215, '137819072207487131', 'Lowy Gale', 'Jijel', '0458959520');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (216, '384159433561561397', 'Duke Shaylynn', 'M Doukal', '0363100735');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (217, '209282052110911299', 'Davidovic Tadd', 'Nakhla', '0275899000');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (218, '992879366160602726', 'Breslauer Charles', 'Beni Djellil', '0433310824');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (219, '225546940040979142', 'Ivanishchev Werner', 'Tadjenanet', '0348604028');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (220, '328601486880964201', 'Matys Cly', 'Terraguelt', '0492908660');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (221, '430693700039365663', 'Pinnijar Katha', 'Beni Zid', '0342163656');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (222, '763491811321002422', 'Harte Irvine', 'Oued Sebaa', '0274256121');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (223, '112815375204621318', 'MacChaell Adolphe', 'Ain Ben Khelil', '0371814532');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (224, '402468957895972335', 'Gilgryst Decca', 'Ain Diss', '0261407277');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (225, '941456809393192244', 'Jacquemet Linea', 'Bouda', '0358296532');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (226, '571984608339126701', 'Sibery Felizio', 'Souidania', '071039645');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (227, '267303351645970767', 'Van Geffen Jaime', 'Ain- Adden', '0247363132');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (228, '105702215919822082', 'Mart Carmel', 'Khenag Maoune', '0343166099');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (229, '480617592802820684', 'Crayk Vivianne', 'Ben Aknoun', '0465663072');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (230, '132940362367228133', 'De Matteis Bentley', 'Ouacif', '0466775722');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (231, '960427515460845178', 'Walton Erinn', 'Aougrout', '0491234526');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (232, '818541458318536946', 'Saggers Karim', 'El Ouinet', '0357323178');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (233, '527757959544164188', 'MacChaell Abdo', 'Benabdelmalek Ramdane', '0269510687');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (234, '935823584252769886', 'Bonnell Lyndel', 'Tizi-Gheniff', '0258808449');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (235, '162986089615523101', 'Delleschi Maximilianus', 'Messelmoun', '0417722136');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (236, '951083997653664116', 'Hardison Rogerio', 'Maamora', '0262825900');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (237, '372656340903656762', 'Broadfield Myrna', 'Souk Ahras', '0431572227');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (238, '813118528497202123', 'Guymer Kris', 'Zeghaia', '0328945298');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (239, '385208836413488475', 'Guilloton Jsandye', 'Bayadha', '0399322637');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (240, '871853913656297969', 'Work Ruthie', 'Bouderbala', '0389906051');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (241, '862590254315955083', 'MacGaughie Inglebert', 'Rouina', '0356213706');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (242, '686887095762172299', 'Serfati Eliza', 'Tassamert', '0392175829');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (243, '538564246143497993', 'Jaxon Zolly', 'Chettia', '0321779155');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (244, '292590783605456158', 'Zavattari Megan', 'Mascara', '0381010481');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (245, '541996816069531392', 'Wimpeney Lynnette', 'Bir-El-Arch', '0374219189');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (246, '367498857636237900', 'Ghiroldi Fedora', 'Ain El Hadid', '0418118730');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (247, '712338694017001094', 'Kolushev Gilberta', 'Beidha Bordj', '066011369');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (248, '837933625642996064', 'Anderbrugge Kelila', 'Tizi', '0258647471');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (249, '603580365738691530', 'Pencost Marylee', 'Tenedla', '0371012557');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (250, '643516748315256354', 'Van Geffen Marten', 'Asfour', '0326078669');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (251, '142315053678551451', 'Langwade Nettle', 'Ouled-Khodeir', '0361526249');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (252, '356238245117554815', 'Heed Brier', 'Ain Kihal', '0482334042');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (253, '519964287278493939', 'Bansal Aurelea', 'Ammari', '0379553964');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (254, '172786561426487190', 'Munsey Swen', 'Chaabat El Ham', '0491178980');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (255, '743454501566804512', 'Soffe Marlyn', 'Debdeb', '0296551190');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (256, '914031359507302906', 'Downs Chastity', 'El-Houidjbet', '074389326');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (257, '744318936736952497', 'Click Francesca', 'Hadjout', '0352083601');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (258, '999805906120464966', 'Mattityahou Ernesta', 'Bouchakroun', '0341495998');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (259, '944391518658649795', 'Hatherill Fania', 'Selmana', '075556238');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (260, '350194224528910163', 'Roja Clywd', 'Touahria', '0349983531');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (261, '572498331436692022', 'Jaram Kai', 'Froha', '0379295292');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (262, '605101367061079807', 'Riddett Deny', 'Djebala', '0493115143');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (263, '198576603203120277', 'Tardiff Nikaniki', 'Hassi Delaa', '0244305928');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (264, '223770427838095476', 'Ruseworth Pacorro', 'Dellys', '0321866825');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (265, '945413567169054009', 'Deaville Moina', 'Guerdjoum', '0388535068');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (266, '726829006414987668', 'Ragsdale Seumas', 'Ain Taya', '0465369085');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (267, '657812805106708864', 'Klimsch Dulcinea', 'Ain-Soltane', '0352589436');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (268, '136525864335512662', 'Wigfall Sean', 'Rahmania', '0386037243');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (269, '103816961036361472', 'Dionisetto Rustie', 'Tamza', '0494368962');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (270, '988842636128920415', 'Truin Bess', 'Djebala', '0371787628');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (271, '426334845623661684', 'Elington Leupold', 'Hadjret Ennous', '0431826476');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (272, '480835982302332023', 'Devereu Garnette', 'Chrea', '0353762739');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (273, '477093917459008996', 'McGinley Odille', 'Ain El Kebira', '0294675052');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (274, '927862263059657007', 'Tardiff Korey', 'Sidi Daoud', '0498570624');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (275, '986628614432342061', 'Harte Ax', 'Machroha', '0352454642');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (276, '265543249414877118', 'Halcro Karyl', 'Chelalet El Adhaoura', '0395269754');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (277, '370942216124900410', 'Maudlen Brooke', 'Tadjena', '0344756180');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (278, '320230503298814338', 'Ragsdale Eda', 'Froha', '0434814528');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (279, '415606026995870911', 'Warricker Roberto', 'Tadjena', '0497880521');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (280, '492057741230002203', 'McQuilliam Vaughan', 'Teniet En Nasr', '0275907323');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (281, '727334952638688249', 'Tuckey Jana', 'Ben Choud', '0371545436');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (282, '122386063509520030', 'Rubin Garnette', 'Stah Guentis', '0346348108');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (283, '975347808836998578', 'Barge Dom', 'Sed Rahal', '0461855855');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (284, '537474122438964123', 'McLarnon Fern', 'Djezzar', '0498212806');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (285, '217536874976043256', 'Shulver Nari', 'Ait Bouaddou', '0347800921');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (286, '881557103476575094', 'Boniface Beniamino', 'Larbaa Nath Irathen', '0273302378');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (287, '714123520631783807', 'Peggrem Adolphus', 'Abelsa', '0341979816');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (288, '903532986791923806', 'Bowdery Robb', 'Nechmaya', '0411249615');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (289, '620074689770255527', 'Clemencon Genny', 'Naima', '0313375531');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (290, '934423655680582882', 'Warnock Jard', 'Toudja', '0356588822');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (291, '462818200241191253', 'Ravens Ilise', 'Mcid', '0436010674');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (292, '776816683626395359', 'Rewcastle Swen', 'Ain Nehala', '0495738728');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (293, '811011502668224578', 'Maren Antony', 'Ouled Gacem', '0263439849');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (294, '120853402091040572', 'Sugar Tamiko', 'Ouled Kihal', '0377768165');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (295, '190819781060065979', 'Ulrik Storm', 'M Doukal', '0274394365');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (296, '471788808964281439', 'Manolov Minetta', 'Tenedla', '064237169');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (297, '454806933728999657', 'Trevor Francine', 'Beni Boussaid', '0496381029');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (298, '257658464494164397', 'Rubin Crichton', 'Boukhelifa', '0263114978');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (299, '657820686777409675', 'Juliff Livvy', 'Cherchell', '0266942591');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (300, '256238900952143390', 'Spincke Robb', 'Sidi Akkacha', '0336821968');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (0, 297, 1, 3, '2023-01-12', '324220230000');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-23' WHERE affaire_id = 0;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('297_0', 0, '2023-02-26', '2023-03-26', '31739', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-02', motif_annulation = 'non paiement coté client' WHERE affaire_id = 0;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (0, 0, NULL, 'non reussi', '2023-03-02');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (1, 159, 1, 2, '2022-03-14', '324120220001');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-06' WHERE affaire_id = 1;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('159_1', 1, '2022-06-14', '2022-07-14', '25800', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 1;
UPDATE Facture SET status = 'paye', date_paiement = '2022-06-23' WHERE facture_id = '159_1';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-25', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 1;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (1, '159_1', '2022-06-27', '25800');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (2, 220, 1, 1, '2023-07-29', '324020230002');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-04' WHERE affaire_id = 2;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('220_2', 2, '2023-11-06', '2023-12-06', '27154', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 2;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-15' WHERE facture_id = '220_2';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-11-19' WHERE affaire_id = 2;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-11-21' WHERE affaire_id = 2;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 2;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (3, 142, 1, 1, '2022-07-01', '324020220003');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-08', date_etude = '2022-08-05',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 3;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (4, 15, 1, 3, '2022-02-02', '324220220004');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-11', date_etude = '2022-02-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 4;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (5, 136, 1, 5, '2023-10-25', '324420230005');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-27' WHERE affaire_id = 5;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('136_5', 5, '2023-11-06', '2023-12-06', '5324', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-11', motif_annulation = 'non paiement coté client' WHERE affaire_id = 5;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (5, 5, NULL, 'non reussi', '2023-11-11');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (6, 220, 1, 1, '2023-11-13', '324020230006');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-18', date_etude = '2023-12-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 6;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (7, 83, 1, 4, '2023-09-02', '324320230007');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-28' WHERE affaire_id = 7;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('83_7', 7, '2023-11-02', '2023-12-02', '15191', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 7;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-04' WHERE facture_id = '83_7';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-11-05' WHERE affaire_id = 7;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-09', motif_annulation = 'réalisation ratée' WHERE affaire_id = 7;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (8, 217, 1, 3, '2023-12-07', '324220230008');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-11' WHERE affaire_id = 8;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('217_8', 8, '2024-01-18', '2024-02-18', '19751', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-23', motif_annulation = 'non paiement coté client' WHERE affaire_id = 8;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (8, 8, NULL, 'non reussi', '2024-01-23');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (9, 34, 1, 4, '2022-09-29', '324320220009');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-23', date_etude = '2022-11-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 9;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (10, 129, 1, 3, '2022-05-18', '324220220010');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-30' WHERE affaire_id = 10;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('129_10', 10, '2022-06-06', '2022-07-06', '7887', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-14', motif_annulation = 'non paiement coté client' WHERE affaire_id = 10;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (10, 10, NULL, 'non reussi', '2022-06-14');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (11, 23, 1, 1, '2022-04-22', '324020220011');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-25', date_etude = '2022-06-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 11;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (12, 35, 1, 2, '2022-10-12', '324120220012');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-14' WHERE affaire_id = 12;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('35_12', 12, '2022-12-20', '2023-01-20', '28437', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 12;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-24' WHERE facture_id = '35_12';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-12-26' WHERE affaire_id = 12;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-30', motif_annulation = 'réalisation ratée' WHERE affaire_id = 12;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (13, 170, 1, 3, '2022-03-10', '324220220013');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-20' WHERE affaire_id = 13;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('170_13', 13, '2022-03-30', '2022-04-30', '5684', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 13;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-08' WHERE facture_id = '170_13';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-04-12' WHERE affaire_id = 13;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-04-13' WHERE affaire_id = 13;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 13;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (14, 285, 1, 3, '2023-10-12', '324220230014');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-22' WHERE affaire_id = 14;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('285_14', 14, '2023-10-29', '2023-11-29', '3718', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 14;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-31' WHERE facture_id = '285_14';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-04', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 14;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (14, '285_14', '2023-11-06', '3718');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (15, 193, 1, 5, '2023-11-26', '324420230015');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-02', date_etude = '2023-12-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 15;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (16, 206, 1, 5, '2022-09-14', '324420220016');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-26', date_etude = '2022-11-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 16;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (17, 108, 1, 2, '2022-09-19', '324120220017');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-19' WHERE affaire_id = 17;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('108_17', 17, '2022-12-25', '2023-01-25', '13423', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-28', motif_annulation = 'non paiement coté client' WHERE affaire_id = 17;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (17, 17, NULL, 'non reussi', '2022-12-28');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (18, 169, 1, 1, '2022-08-25', '324020220018');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-09', date_etude = '2022-10-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 18;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (19, 148, 1, 5, '2022-07-04', '324420220019');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-08' WHERE affaire_id = 19;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('148_19', 19, '2022-10-14', '2022-11-14', '6004', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 19;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-18' WHERE facture_id = '148_19';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-10-19' WHERE affaire_id = 19;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-10-22' WHERE affaire_id = 19;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 19;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (20, 98, 1, 4, '2022-07-31', '324320220020');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-28', date_etude = '2022-08-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 20;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (21, 230, 1, 5, '2022-04-13', '324420220021');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-08' WHERE affaire_id = 21;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('230_21', 21, '2022-05-17', '2022-06-17', '12479', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 21;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (21, 21, NULL, 'non reussi', '2022-05-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (22, 126, 1, 4, '2022-09-16', '324320220022');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-28', date_etude = '2022-09-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 22;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (23, 117, 1, 1, '2022-07-02', '324020220023');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-02' WHERE affaire_id = 23;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('117_23', 23, '2022-08-04', '2022-09-04', '15260', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 23;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-10' WHERE facture_id = '117_23';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-08-14' WHERE affaire_id = 23;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-08-19' WHERE affaire_id = 23;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 23;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (24, 85, 1, 1, '2022-07-23', '324020220024');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-11', date_etude = '2022-08-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 24;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (25, 61, 1, 4, '2023-12-05', '324320230025');
UPDATE Affaire SET status_id = 2, date_etude = '2024-02-29' WHERE affaire_id = 25;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('61_25', 25, '2024-03-01', '2024-04-01', '3605', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-06', motif_annulation = 'non paiement coté client' WHERE affaire_id = 25;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (25, 25, NULL, 'non reussi', '2024-03-06');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (26, 18, 1, 5, '2022-08-31', '324420220026');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-25' WHERE affaire_id = 26;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('18_26', 26, '2022-09-30', '2022-10-30', '19235', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-09', motif_annulation = 'non paiement coté client' WHERE affaire_id = 26;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (26, 26, NULL, 'non reussi', '2022-10-09');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (27, 271, 1, 3, '2022-12-11', '324220220027');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-26', date_etude = '2023-01-13',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 27;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (28, 211, 1, 4, '2023-01-13', '324320230028');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-26' WHERE affaire_id = 28;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('211_28', 28, '2023-02-04', '2023-03-04', '10100', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-12', motif_annulation = 'non paiement coté client' WHERE affaire_id = 28;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (28, 28, NULL, 'non reussi', '2023-02-12');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (29, 223, 1, 4, '2022-03-21', '324320220029');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-01', date_etude = '2022-03-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 29;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (30, 209, 1, 3, '2022-01-18', '324220220030');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-26' WHERE affaire_id = 30;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('209_30', 30, '2022-03-27', '2022-04-27', '10524', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 30;
UPDATE Facture SET status = 'paye', date_paiement = '2022-03-30' WHERE facture_id = '209_30';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-04-02' WHERE affaire_id = 30;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-06', motif_annulation = 'réalisation ratée' WHERE affaire_id = 30;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (31, 235, 1, 3, '2022-11-05', '324220220031');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-04', date_etude = '2022-11-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 31;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (32, 142, 1, 1, '2023-06-15', '324020230032');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-08' WHERE affaire_id = 32;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('142_32', 32, '2023-08-16', '2023-09-16', '16147', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 32;
UPDATE Facture SET status = 'paye', date_paiement = '2023-08-18' WHERE facture_id = '142_32';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-08-19' WHERE affaire_id = 32;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-20', motif_annulation = 'réalisation ratée' WHERE affaire_id = 32;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (33, 117, 1, 5, '2023-04-01', '324420230033');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-01', date_etude = '2023-05-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 33;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (34, 213, 1, 1, '2022-08-30', '324020220034');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-19' WHERE affaire_id = 34;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('213_34', 34, '2022-10-27', '2022-11-27', '24972', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 34;
UPDATE Facture SET status = 'paye', date_paiement = '2022-11-03' WHERE facture_id = '213_34';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-11-05' WHERE affaire_id = 34;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-11-08' WHERE affaire_id = 34;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 34;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (35, 80, 1, 2, '2023-05-05', '324120230035');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-25' WHERE affaire_id = 35;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('80_35', 35, '2023-07-27', '2023-08-27', '4629', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 35;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-31' WHERE facture_id = '80_35';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-04', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 35;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (35, '80_35', '2023-08-08', '4629');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (36, 287, 1, 1, '2022-03-18', '324020220036');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-13' WHERE affaire_id = 36;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('287_36', 36, '2022-05-23', '2022-06-23', '30414', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-27', motif_annulation = 'non paiement coté client' WHERE affaire_id = 36;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (36, 36, NULL, 'non reussi', '2022-05-27');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (37, 206, 1, 4, '2022-03-27', '324320220037');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-06' WHERE affaire_id = 37;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('206_37', 37, '2022-04-11', '2022-05-11', '18848', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 37;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-21' WHERE facture_id = '206_37';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-23', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 37;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (37, '206_37', '2022-04-28', '18848');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (38, 148, 1, 1, '2023-08-20', '324020230038');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-01', date_etude = '2023-10-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 38;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (39, 227, 1, 1, '2022-06-27', '324020220039');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-08', date_etude = '2022-07-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 39;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (40, 243, 1, 2, '2022-12-14', '324120220040');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-01' WHERE affaire_id = 40;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('243_40', 40, '2023-03-05', '2023-04-05', '28179', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-13', motif_annulation = 'non paiement coté client' WHERE affaire_id = 40;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (40, 40, NULL, 'non reussi', '2023-03-13');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (41, 49, 1, 3, '2023-01-12', '324220230041');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-26', date_etude = '2023-02-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 41;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (42, 110, 1, 3, '2022-06-15', '324220220042');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-21', date_etude = '2022-06-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 42;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (43, 273, 1, 5, '2023-11-23', '324420230043');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-06-03', date_etude = '2023-12-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 43;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (44, 13, 1, 5, '2023-01-05', '324420230044');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-04' WHERE affaire_id = 44;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('13_44', 44, '2023-02-05', '2023-03-05', '6520', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 44;
UPDATE Facture SET status = 'paye', date_paiement = '2023-02-13' WHERE facture_id = '13_44';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-02-15' WHERE affaire_id = 44;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-19', motif_annulation = 'réalisation ratée' WHERE affaire_id = 44;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (45, 165, 1, 5, '2022-03-12', '324420220045');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-30' WHERE affaire_id = 45;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('165_45', 45, '2022-06-01', '2022-07-01', '15172', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 45;
UPDATE Facture SET status = 'paye', date_paiement = '2022-06-08' WHERE facture_id = '165_45';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-06-11' WHERE affaire_id = 45;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-13', motif_annulation = 'réalisation ratée' WHERE affaire_id = 45;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (46, 218, 1, 3, '2023-04-19', '324220230046');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-26' WHERE affaire_id = 46;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('218_46', 46, '2023-07-27', '2023-08-27', '15332', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-28', motif_annulation = 'non paiement coté client' WHERE affaire_id = 46;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (46, 46, NULL, 'non reussi', '2023-07-28');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (47, 27, 1, 5, '2023-11-24', '324420230047');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-03' WHERE affaire_id = 47;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('27_47', 47, '2023-12-05', '2024-01-05', '15156', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 47;
UPDATE Facture SET status = 'paye', date_paiement = '2023-12-12' WHERE facture_id = '27_47';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-13', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 47;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (47, '27_47', '2023-12-14', '15156');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (48, 152, 1, 3, '2022-06-02', '324220220048');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-22', date_etude = '2022-07-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 48;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (49, 102, 1, 1, '2023-04-06', '324020230049');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-22' WHERE affaire_id = 49;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('102_49', 49, '2023-04-30', '2023-05-30', '24194', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 49;
UPDATE Facture SET status = 'paye', date_paiement = '2023-05-01' WHERE facture_id = '102_49';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-05-02' WHERE affaire_id = 49;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-05-04' WHERE affaire_id = 49;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 49;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (50, 128, 1, 3, '2023-01-13', '324220230050');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-04' WHERE affaire_id = 50;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('128_50', 50, '2023-03-09', '2023-04-09', '10133', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 50;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-13' WHERE facture_id = '128_50';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-03-14' WHERE affaire_id = 50;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-03-19' WHERE affaire_id = 50;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 50;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (51, 117, 1, 4, '2023-11-21', '324320230051');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-26', date_etude = '2023-12-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 51;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (52, 217, 1, 2, '2023-06-29', '324120230052');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-07', date_etude = '2023-08-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 52;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (53, 91, 1, 4, '2022-10-03', '324320220053');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-07', date_etude = '2022-10-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 53;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (54, 234, 1, 3, '2022-10-05', '324220220054');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-01' WHERE affaire_id = 54;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('234_54', 54, '2023-01-10', '2023-02-10', '21391', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 54;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-20' WHERE facture_id = '234_54';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-25', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 54;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (54, '234_54', '2023-01-30', '21391');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (55, 72, 1, 4, '2023-06-21', '324320230055');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-08', date_etude = '2023-08-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 55;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (56, 17, 1, 2, '2023-03-25', '324120230056');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-29' WHERE affaire_id = 56;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('17_56', 56, '2023-05-01', '2023-06-01', '198', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 56;
UPDATE Facture SET status = 'paye', date_paiement = '2023-05-05' WHERE facture_id = '17_56';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-07', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 56;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (56, '17_56', '2023-05-08', '198');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (57, 264, 1, 4, '2022-03-31', '324320220057');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-27' WHERE affaire_id = 57;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('264_57', 57, '2022-06-02', '2022-07-02', '3940', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 57;
UPDATE Facture SET status = 'paye', date_paiement = '2022-06-09' WHERE facture_id = '264_57';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-06-12' WHERE affaire_id = 57;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-17', motif_annulation = 'réalisation ratée' WHERE affaire_id = 57;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (58, 222, 1, 4, '2023-05-30', '324320230058');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-24', date_etude = '2023-06-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 58;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (59, 207, 1, 1, '2022-09-04', '324020220059');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-09', date_etude = '2022-09-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 59;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (60, 217, 1, 2, '2022-03-13', '324120220060');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-27', date_etude = '2022-04-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 60;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (61, 212, 1, 5, '2022-06-14', '324420220061');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-14' WHERE affaire_id = 61;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('212_61', 61, '2022-08-16', '2022-09-16', '12872', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 61;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-18' WHERE facture_id = '212_61';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-08-19' WHERE affaire_id = 61;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-08-24' WHERE affaire_id = 61;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 61;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (62, 50, 1, 2, '2023-10-10', '324120230062');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-14' WHERE affaire_id = 62;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('50_62', 62, '2024-01-16', '2024-02-16', '28605', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 62;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-24' WHERE facture_id = '50_62';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2024-01-25' WHERE affaire_id = 62;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2024-01-30' WHERE affaire_id = 62;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 62;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (63, 140, 1, 1, '2023-10-24', '324020230063');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-09', date_etude = '2023-11-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 63;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (64, 63, 1, 5, '2022-05-01', '324420220064');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-30' WHERE affaire_id = 64;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('63_64', 64, '2022-08-06', '2022-09-06', '6053', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 64;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-08' WHERE facture_id = '63_64';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-11', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 64;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (64, '63_64', '2022-08-12', '6053');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (65, 82, 1, 1, '2023-08-11', '324020230065');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-03' WHERE affaire_id = 65;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('82_65', 65, '2023-11-10', '2023-12-10', '12503', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-15', motif_annulation = 'non paiement coté client' WHERE affaire_id = 65;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (65, 65, NULL, 'non reussi', '2023-11-15');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (66, 283, 1, 3, '2022-10-30', '324220220066');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-10' WHERE affaire_id = 66;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('283_66', 66, '2022-12-12', '2023-01-12', '23890', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-21', motif_annulation = 'non paiement coté client' WHERE affaire_id = 66;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (66, 66, NULL, 'non reussi', '2022-12-21');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (67, 126, 1, 3, '2023-06-22', '324220230067');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-13' WHERE affaire_id = 67;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('126_67', 67, '2023-08-23', '2023-09-23', '9230', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-31', motif_annulation = 'non paiement coté client' WHERE affaire_id = 67;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (67, 67, NULL, 'non reussi', '2023-08-31');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (68, 90, 1, 5, '2022-12-10', '324420220068');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-11' WHERE affaire_id = 68;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('90_68', 68, '2022-12-16', '2023-01-16', '10193', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 68;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-21' WHERE facture_id = '90_68';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-12-25' WHERE affaire_id = 68;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-12-26' WHERE affaire_id = 68;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 68;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (69, 58, 1, 4, '2022-02-28', '324320220069');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-14' WHERE affaire_id = 69;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('58_69', 69, '2022-05-24', '2022-06-24', '17888', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-25', motif_annulation = 'non paiement coté client' WHERE affaire_id = 69;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (69, 69, NULL, 'non reussi', '2022-05-25');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (70, 221, 1, 4, '2023-03-27', '324320230070');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-04' WHERE affaire_id = 70;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('221_70', 70, '2023-07-06', '2023-08-06', '2916', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 70;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-14' WHERE facture_id = '221_70';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-19', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 70;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (70, '221_70', '2023-07-23', '2916');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (71, 77, 1, 4, '2022-07-03', '324320220071');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-10' WHERE affaire_id = 71;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('77_71', 71, '2022-08-18', '2022-09-18', '22179', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 71;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-24' WHERE facture_id = '77_71';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-08-29' WHERE affaire_id = 71;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-01', motif_annulation = 'réalisation ratée' WHERE affaire_id = 71;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (72, 169, 1, 3, '2023-04-06', '324220230072');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-06', date_etude = '2023-05-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 72;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (73, 152, 1, 1, '2022-09-16', '324020220073');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-07', date_etude = '2022-10-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 73;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (74, 43, 1, 1, '2023-06-07', '324020230074');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-30', date_etude = '2023-07-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 74;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (75, 135, 1, 5, '2023-07-24', '324420230075');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-17' WHERE affaire_id = 75;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('135_75', 75, '2023-09-27', '2023-10-27', '25680', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-06', motif_annulation = 'non paiement coté client' WHERE affaire_id = 75;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (75, 75, NULL, 'non reussi', '2023-10-06');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (76, 243, 1, 4, '2023-08-01', '324320230076');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-08', date_etude = '2023-09-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 76;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (77, 72, 1, 3, '2023-05-26', '324220230077');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-10', date_etude = '2023-05-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 77;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (78, 164, 1, 4, '2022-06-07', '324320220078');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-04' WHERE affaire_id = 78;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('164_78', 78, '2022-09-12', '2022-10-12', '8757', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-16', motif_annulation = 'non paiement coté client' WHERE affaire_id = 78;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (78, 78, NULL, 'non reussi', '2022-09-16');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (79, 112, 1, 3, '2023-05-18', '324220230079');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-27', date_etude = '2023-06-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 79;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (80, 117, 1, 5, '2022-11-10', '324420220080');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-30' WHERE affaire_id = 80;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('117_80', 80, '2022-12-07', '2023-01-07', '4473', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 80;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-11' WHERE facture_id = '117_80';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-13', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 80;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (80, '117_80', '2022-12-16', '4473');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (81, 162, 1, 5, '2023-09-09', '324420230081');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-06', date_etude = '2023-10-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 81;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (82, 264, 1, 3, '2022-01-17', '324220220082');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-03', date_etude = '2022-02-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 82;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (83, 270, 1, 2, '2023-03-07', '324120230083');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-19', date_etude = '2023-03-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 83;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (84, 75, 1, 2, '2023-06-05', '324120230084');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-23' WHERE affaire_id = 84;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('75_84', 84, '2023-09-02', '2023-10-02', '29096', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 84;
UPDATE Facture SET status = 'paye', date_paiement = '2023-09-11' WHERE facture_id = '75_84';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-09-16' WHERE affaire_id = 84;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-17', motif_annulation = 'réalisation ratée' WHERE affaire_id = 84;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (85, 136, 1, 3, '2022-05-20', '324220220085');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-06' WHERE affaire_id = 85;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('136_85', 85, '2022-08-14', '2022-09-14', '19800', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-17', motif_annulation = 'non paiement coté client' WHERE affaire_id = 85;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (85, 85, NULL, 'non reussi', '2022-08-17');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (86, 292, 1, 1, '2022-10-25', '324020220086');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-26' WHERE affaire_id = 86;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('292_86', 86, '2023-01-30', '2023-03-02', '23485', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-05', motif_annulation = 'non paiement coté client' WHERE affaire_id = 86;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (86, 86, NULL, 'non reussi', '2023-02-05');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (87, 247, 1, 1, '2022-09-08', '324020220087');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-30' WHERE affaire_id = 87;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('247_87', 87, '2022-10-01', '2022-11-01', '21256', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-09', motif_annulation = 'non paiement coté client' WHERE affaire_id = 87;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (87, 87, NULL, 'non reussi', '2022-10-09');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (88, 1, 1, 4, '2023-04-28', '324320230088');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-27', date_etude = '2023-05-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 88;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (89, 13, 1, 3, '2022-09-08', '324220220089');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-27' WHERE affaire_id = 89;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('13_89', 89, '2022-11-30', '2022-12-30', '2507', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-03', motif_annulation = 'non paiement coté client' WHERE affaire_id = 89;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (89, 89, NULL, 'non reussi', '2022-12-03');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (90, 60, 1, 4, '2023-06-02', '324320230090');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-29' WHERE affaire_id = 90;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('60_90', 90, '2023-06-30', '2023-07-30', '5469', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 90;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-01' WHERE facture_id = '60_90';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-07-04' WHERE affaire_id = 90;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-05', motif_annulation = 'réalisation ratée' WHERE affaire_id = 90;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (91, 251, 1, 1, '2022-11-21', '324020220091');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-24' WHERE affaire_id = 91;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('251_91', 91, '2023-01-31', '2023-03-03', '23839', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 91;
UPDATE Facture SET status = 'paye', date_paiement = '2023-02-08' WHERE facture_id = '251_91';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-13', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 91;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (91, '251_91', '2023-02-18', '23839');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (92, 120, 1, 5, '2022-01-06', '324420220092');
UPDATE Affaire SET status_id = 2, date_etude = '2022-02-22' WHERE affaire_id = 92;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('120_92', 92, '2022-03-03', '2022-04-03', '29379', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-13', motif_annulation = 'non paiement coté client' WHERE affaire_id = 92;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (92, 92, NULL, 'non reussi', '2022-03-13');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (93, 82, 1, 3, '2023-07-21', '324220230093');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-02', date_etude = '2023-07-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 93;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (94, 21, 1, 2, '2023-11-17', '324120230094');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-21' WHERE affaire_id = 94;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('21_94', 94, '2023-12-29', '2024-01-29', '3986', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-08', motif_annulation = 'non paiement coté client' WHERE affaire_id = 94;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (94, 94, NULL, 'non reussi', '2024-01-08');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (95, 20, 1, 3, '2023-09-29', '324220230095');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-17', date_etude = '2023-11-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 95;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (96, 287, 1, 2, '2022-01-04', '324120220096');
UPDATE Affaire SET status_id = 2, date_etude = '2022-02-16' WHERE affaire_id = 96;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('287_96', 96, '2022-02-18', '2022-03-18', '24073', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-02-21', motif_annulation = 'non paiement coté client' WHERE affaire_id = 96;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (96, 96, NULL, 'non reussi', '2022-02-21');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (97, 162, 1, 2, '2022-08-17', '324120220097');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-19', date_etude = '2022-08-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 97;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (98, 89, 1, 4, '2023-08-28', '324320230098');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-28', date_etude = '2023-10-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 98;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (99, 241, 1, 4, '2023-02-06', '324320230099');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-03', date_etude = '2023-03-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 99;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (100, 103, 1, 4, '2023-03-10', '324320230100');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-22', date_etude = '2023-04-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 100;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (101, 46, 1, 5, '2023-11-17', '324420230101');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-05' WHERE affaire_id = 101;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('46_101', 101, '2024-01-08', '2024-02-08', '32762', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 101;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-18' WHERE facture_id = '46_101';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2024-01-23' WHERE affaire_id = 101;
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-28', motif_annulation = 'réalisation ratée' WHERE affaire_id = 101;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (102, 173, 1, 1, '2023-08-25', '324020230102');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-12', date_etude = '2023-08-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 102;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (103, 179, 1, 5, '2023-07-13', '324420230103');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-28', date_etude = '2023-08-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 103;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (104, 6, 1, 5, '2023-08-03', '324420230104');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-08' WHERE affaire_id = 104;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('6_104', 104, '2023-11-17', '2023-12-17', '18522', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 104;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-24' WHERE facture_id = '6_104';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-11-25' WHERE affaire_id = 104;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-11-29' WHERE affaire_id = 104;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 104;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (105, 59, 1, 2, '2022-06-13', '324120220105');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-06', date_etude = '2022-07-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 105;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (106, 25, 1, 1, '2022-10-28', '324020220106');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-14' WHERE affaire_id = 106;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('25_106', 106, '2023-01-23', '2023-02-23', '9541', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 106;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-24' WHERE facture_id = '25_106';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-27', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 106;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (106, '25_106', '2023-01-31', '9541');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (107, 61, 1, 2, '2022-05-27', '324120220107');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-19', date_etude = '2022-06-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 107;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (108, 9, 1, 5, '2022-08-16', '324420220108');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-24' WHERE affaire_id = 108;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('9_108', 108, '2022-08-31', '2022-10-01', '3721', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-06', motif_annulation = 'non paiement coté client' WHERE affaire_id = 108;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (108, 108, NULL, 'non reussi', '2022-09-06');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (109, 228, 1, 1, '2022-03-02', '324020220109');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-18', date_etude = '2022-03-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 109;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (110, 233, 1, 3, '2023-02-16', '324220230110');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-09', date_etude = '2023-03-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 110;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (111, 284, 1, 1, '2022-01-05', '324020220111');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-06', date_etude = '2022-01-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 111;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (112, 16, 1, 1, '2022-08-17', '324020220112');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-06', date_etude = '2022-09-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 112;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (113, 83, 1, 2, '2023-05-27', '324120230113');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-15', date_etude = '2023-06-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 113;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (114, 225, 1, 5, '2022-12-06', '324420220114');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-19' WHERE affaire_id = 114;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('225_114', 114, '2023-01-29', '2023-03-01', '28224', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 114;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-30' WHERE facture_id = '225_114';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-01', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 114;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (114, '225_114', '2023-02-06', '28224');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (115, 94, 1, 2, '2023-04-12', '324120230115');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-14' WHERE affaire_id = 115;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('94_115', 115, '2023-06-18', '2023-07-18', '17157', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 115;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (115, 115, NULL, 'non reussi', '2023-06-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (116, 12, 1, 3, '2023-07-24', '324220230116');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-14' WHERE affaire_id = 116;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('12_116', 116, '2023-10-23', '2023-11-23', '26874', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 116;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-24' WHERE facture_id = '12_116';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-27', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 116;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (116, '12_116', '2023-11-01', '26874');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (117, 73, 1, 2, '2022-12-30', '324120220117');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-06', date_etude = '2023-02-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 117;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (118, 149, 1, 2, '2023-10-04', '324120230118');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-29', date_etude = '2023-11-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 118;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (119, 32, 1, 4, '2023-10-12', '324320230119');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-11' WHERE affaire_id = 119;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('32_119', 119, '2023-12-19', '2024-01-19', '10300', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 119;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (119, 119, NULL, 'non reussi', '2023-12-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (120, 225, 1, 2, '2022-09-05', '324120220120');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-05' WHERE affaire_id = 120;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('225_120', 120, '2022-11-09', '2022-12-09', '29990', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 120;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (120, 120, NULL, 'non reussi', '2022-11-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (121, 280, 1, 5, '2023-06-13', '324420230121');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-05' WHERE affaire_id = 121;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('280_121', 121, '2023-09-14', '2023-10-14', '24339', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 121;
UPDATE Facture SET status = 'paye', date_paiement = '2023-09-16' WHERE facture_id = '280_121';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-09-19' WHERE affaire_id = 121;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-21', motif_annulation = 'réalisation ratée' WHERE affaire_id = 121;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (122, 234, 1, 1, '2022-08-20', '324020220122');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-13' WHERE affaire_id = 122;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('234_122', 122, '2022-11-18', '2022-12-18', '20304', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 122;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (122, 122, NULL, 'non reussi', '2022-11-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (123, 230, 1, 4, '2022-09-20', '324320220123');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-29', date_etude = '2022-10-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 123;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (124, 201, 1, 3, '2022-07-02', '324220220124');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-05' WHERE affaire_id = 124;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('201_124', 124, '2022-10-13', '2022-11-13', '10359', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 124;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-22' WHERE facture_id = '201_124';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-27', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 124;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (124, '201_124', '2022-11-01', '10359');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (125, 85, 1, 2, '2022-01-17', '324120220125');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-15' WHERE affaire_id = 125;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('85_125', 125, '2022-04-21', '2022-05-21', '26647', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 125;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-22' WHERE facture_id = '85_125';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-04-25' WHERE affaire_id = 125;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-04-27' WHERE affaire_id = 125;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 125;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (126, 103, 1, 5, '2022-02-10', '324420220126');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-26', date_etude = '2022-03-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 126;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (127, 181, 1, 5, '2023-11-05', '324420230127');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-26' WHERE affaire_id = 127;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('181_127', 127, '2023-12-31', '2024-01-31', '14124', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 127;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-06' WHERE facture_id = '181_127';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2024-01-08' WHERE affaire_id = 127;
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-13', motif_annulation = 'réalisation ratée' WHERE affaire_id = 127;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (128, 104, 1, 5, '2023-05-22', '324420230128');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-30' WHERE affaire_id = 128;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('104_128', 128, '2023-08-03', '2023-09-03', '12119', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 128;
UPDATE Facture SET status = 'paye', date_paiement = '2023-08-05' WHERE facture_id = '104_128';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-08-09' WHERE affaire_id = 128;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-08-12' WHERE affaire_id = 128;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 128;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (129, 175, 1, 1, '2022-10-24', '324020220129');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-02' WHERE affaire_id = 129;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('175_129', 129, '2022-12-06', '2023-01-06', '14594', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 129;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-14' WHERE facture_id = '175_129';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-15', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 129;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (129, '175_129', '2022-12-17', '14594');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (130, 272, 1, 5, '2023-05-31', '324420230130');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-10' WHERE affaire_id = 130;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('272_130', 130, '2023-08-13', '2023-09-13', '27648', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-23', motif_annulation = 'non paiement coté client' WHERE affaire_id = 130;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (130, 130, NULL, 'non reussi', '2023-08-23');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (131, 91, 1, 4, '2022-03-27', '324320220131');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-03' WHERE affaire_id = 131;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('91_131', 131, '2022-07-05', '2022-08-05', '27874', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-13', motif_annulation = 'non paiement coté client' WHERE affaire_id = 131;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (131, 131, NULL, 'non reussi', '2022-07-13');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (132, 1, 1, 3, '2022-03-09', '324220220132');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-19', date_etude = '2022-03-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 132;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (133, 148, 1, 3, '2023-09-01', '324220230133');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-27' WHERE affaire_id = 133;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('148_133', 133, '2023-10-04', '2023-11-04', '7756', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 133;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-07' WHERE facture_id = '148_133';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-10-10' WHERE affaire_id = 133;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-10-13' WHERE affaire_id = 133;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 133;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (134, 196, 1, 4, '2022-06-02', '324320220134');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-03' WHERE affaire_id = 134;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('196_134', 134, '2022-07-05', '2022-08-05', '2041', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-09', motif_annulation = 'non paiement coté client' WHERE affaire_id = 134;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (134, 134, NULL, 'non reussi', '2022-07-09');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (135, 38, 1, 4, '2023-08-30', '324320230135');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-02', date_etude = '2023-09-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 135;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (136, 203, 1, 3, '2022-05-11', '324220220136');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-18' WHERE affaire_id = 136;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('203_136', 136, '2022-06-21', '2022-07-21', '22278', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-25', motif_annulation = 'non paiement coté client' WHERE affaire_id = 136;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (136, 136, NULL, 'non reussi', '2022-06-25');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (137, 105, 1, 3, '2022-02-03', '324220220137');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-23' WHERE affaire_id = 137;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('105_137', 137, '2022-05-03', '2022-06-03', '3018', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-07', motif_annulation = 'non paiement coté client' WHERE affaire_id = 137;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (137, 137, NULL, 'non reussi', '2022-05-07');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (138, 77, 1, 1, '2023-09-19', '324020230138');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-31', date_etude = '2023-10-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 138;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (139, 165, 1, 2, '2022-03-01', '324120220139');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-24', date_etude = '2022-03-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 139;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (140, 284, 1, 3, '2023-07-28', '324220230140');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-15' WHERE affaire_id = 140;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('284_140', 140, '2023-09-17', '2023-10-17', '3747', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 140;
UPDATE Facture SET status = 'paye', date_paiement = '2023-09-20' WHERE facture_id = '284_140';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-09-22' WHERE affaire_id = 140;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-09-27' WHERE affaire_id = 140;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 140;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (141, 84, 1, 2, '2022-07-28', '324120220141');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-20' WHERE affaire_id = 141;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('84_141', 141, '2022-08-22', '2022-09-22', '3546', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 141;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (141, 141, NULL, 'non reussi', '2022-08-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (142, 111, 1, 3, '2022-08-01', '324220220142');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-24', date_etude = '2022-09-03',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 142;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (143, 230, 1, 2, '2022-09-12', '324120220143');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-13', date_etude = '2022-09-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 143;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (144, 245, 1, 4, '2022-11-04', '324320220144');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-23' WHERE affaire_id = 144;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('245_144', 144, '2023-01-01', '2023-02-01', '9592', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-04', motif_annulation = 'non paiement coté client' WHERE affaire_id = 144;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (144, 144, NULL, 'non reussi', '2023-01-04');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (145, 110, 1, 3, '2022-11-05', '324220220145');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-19', date_etude = '2022-11-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 145;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (146, 227, 1, 3, '2023-05-02', '324220230146');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-05', date_etude = '2023-06-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 146;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (147, 242, 1, 5, '2022-09-11', '324420220147');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-07', date_etude = '2022-09-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 147;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (148, 82, 1, 5, '2022-02-17', '324420220148');
UPDATE Affaire SET status_id = 2, date_etude = '2022-02-28' WHERE affaire_id = 148;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('82_148', 148, '2022-03-02', '2022-04-02', '3112', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-09', motif_annulation = 'non paiement coté client' WHERE affaire_id = 148;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (148, 148, NULL, 'non reussi', '2022-03-09');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (149, 216, 1, 1, '2022-02-14', '324020220149');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-07' WHERE affaire_id = 149;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('216_149', 149, '2022-04-14', '2022-05-14', '3001', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 149;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-21' WHERE facture_id = '216_149';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-25', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 149;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (149, '216_149', '2022-04-27', '3001');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (150, 54, 1, 3, '2022-06-12', '324220220150');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-19', date_etude = '2022-06-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 150;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (151, 282, 1, 4, '2022-07-10', '324320220151');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-15' WHERE affaire_id = 151;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('282_151', 151, '2022-08-21', '2022-09-21', '20066', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-26', motif_annulation = 'non paiement coté client' WHERE affaire_id = 151;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (151, 151, NULL, 'non reussi', '2022-08-26');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (152, 23, 1, 3, '2023-07-24', '324220230152');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-21' WHERE affaire_id = 152;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('23_152', 152, '2023-09-24', '2023-10-24', '4189', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 152;
UPDATE Facture SET status = 'paye', date_paiement = '2023-09-30' WHERE facture_id = '23_152';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-10-01' WHERE affaire_id = 152;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-05', motif_annulation = 'réalisation ratée' WHERE affaire_id = 152;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (153, 87, 1, 4, '2023-02-02', '324320230153');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-14', date_etude = '2023-03-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 153;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (154, 296, 1, 4, '2023-02-03', '324320230154');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-03' WHERE affaire_id = 154;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('296_154', 154, '2023-03-06', '2023-04-06', '563', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 154;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-15' WHERE facture_id = '296_154';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-03-19' WHERE affaire_id = 154;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-22', motif_annulation = 'réalisation ratée' WHERE affaire_id = 154;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (155, 240, 1, 4, '2022-12-18', '324320220155');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-20', date_etude = '2023-01-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 155;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (156, 72, 1, 3, '2022-12-18', '324220220156');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-29' WHERE affaire_id = 156;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('72_156', 156, '2023-01-02', '2023-02-02', '3134', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 156;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-05' WHERE facture_id = '72_156';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-06', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 156;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (156, '72_156', '2023-01-07', '3134');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (157, 57, 1, 2, '2023-08-10', '324120230157');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-03', date_etude = '2023-09-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 157;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (158, 141, 1, 2, '2023-09-17', '324120230158');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-07', date_etude = '2023-10-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 158;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (159, 24, 1, 3, '2022-08-13', '324220220159');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-21', date_etude = '2022-10-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 159;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (160, 15, 1, 5, '2022-08-18', '324420220160');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-04' WHERE affaire_id = 160;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('15_160', 160, '2022-09-14', '2022-10-14', '30945', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-22', motif_annulation = 'non paiement coté client' WHERE affaire_id = 160;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (160, 160, NULL, 'non reussi', '2022-09-22');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (161, 11, 1, 4, '2022-11-25', '324320220161');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-10', date_etude = '2023-01-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 161;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (162, 296, 1, 2, '2022-03-20', '324120220162');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-21' WHERE affaire_id = 162;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('296_162', 162, '2022-04-24', '2022-05-24', '2592', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-02', motif_annulation = 'non paiement coté client' WHERE affaire_id = 162;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (162, 162, NULL, 'non reussi', '2022-05-02');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (163, 45, 1, 4, '2023-11-30', '324320230163');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-16', date_etude = '2023-12-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 163;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (164, 22, 1, 5, '2023-12-27', '324420230164');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-19', date_etude = '2024-01-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 164;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (165, 11, 1, 2, '2022-11-01', '324120220165');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-30' WHERE affaire_id = 165;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('11_165', 165, '2023-01-31', '2023-03-03', '19485', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 165;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (165, 165, NULL, 'non reussi', '2023-02-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (166, 90, 1, 2, '2022-09-22', '324120220166');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-28' WHERE affaire_id = 166;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('90_166', 166, '2022-11-07', '2022-12-07', '18178', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 166;
UPDATE Facture SET status = 'paye', date_paiement = '2022-11-08' WHERE facture_id = '90_166';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-11-10' WHERE affaire_id = 166;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-12', motif_annulation = 'réalisation ratée' WHERE affaire_id = 166;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (167, 238, 1, 5, '2023-06-15', '324420230167');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-09' WHERE affaire_id = 167;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('238_167', 167, '2023-07-16', '2023-08-16', '2106', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 167;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-24' WHERE facture_id = '238_167';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-07-29' WHERE affaire_id = 167;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-08-03' WHERE affaire_id = 167;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 167;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (168, 210, 1, 4, '2023-12-08', '324320230168');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-08', date_etude = '2024-01-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 168;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (169, 107, 1, 5, '2022-12-03', '324420220169');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-03', date_etude = '2023-02-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 169;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (170, 39, 1, 3, '2022-07-17', '324220220170');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-14', date_etude = '2022-09-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 170;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (171, 15, 1, 5, '2023-03-11', '324420230171');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-18' WHERE affaire_id = 171;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('15_171', 171, '2023-04-22', '2023-05-22', '24628', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 171;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-24' WHERE facture_id = '15_171';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-04-25' WHERE affaire_id = 171;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-04-27' WHERE affaire_id = 171;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 171;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (172, 203, 1, 4, '2023-05-29', '324320230172');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-05' WHERE affaire_id = 172;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('203_172', 172, '2023-08-07', '2023-09-07', '16317', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-08', motif_annulation = 'non paiement coté client' WHERE affaire_id = 172;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (172, 172, NULL, 'non reussi', '2023-08-08');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (173, 297, 1, 1, '2022-05-19', '324020220173');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-03' WHERE affaire_id = 173;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('297_173', 173, '2022-07-05', '2022-08-05', '8314', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-11', motif_annulation = 'non paiement coté client' WHERE affaire_id = 173;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (173, 173, NULL, 'non reussi', '2022-07-11');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (174, 55, 1, 4, '2022-11-16', '324320220174');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-07', date_etude = '2022-12-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 174;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (175, 200, 1, 2, '2023-11-05', '324120230175');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-19' WHERE affaire_id = 175;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('200_175', 175, '2023-11-28', '2023-12-28', '3629', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 175;
UPDATE Facture SET status = 'paye', date_paiement = '2023-12-02' WHERE facture_id = '200_175';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-12-06' WHERE affaire_id = 175;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-11', motif_annulation = 'réalisation ratée' WHERE affaire_id = 175;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (176, 256, 1, 4, '2022-12-15', '324320220176');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-10', date_etude = '2023-01-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 176;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (177, 276, 1, 1, '2022-06-10', '324020220177');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-27', date_etude = '2022-07-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 177;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (178, 207, 1, 4, '2022-04-19', '324320220178');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-04', date_etude = '2022-06-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 178;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (179, 246, 1, 3, '2022-04-20', '324220220179');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-27', date_etude = '2022-05-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 179;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (180, 68, 1, 4, '2022-10-31', '324320220180');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-24', date_etude = '2022-12-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 180;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (181, 163, 1, 1, '2023-02-28', '324020230181');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-05', date_etude = '2023-04-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 181;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (182, 115, 1, 1, '2023-10-31', '324020230182');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-31' WHERE affaire_id = 182;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('115_182', 182, '2024-01-06', '2024-02-06', '26045', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 182;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-14' WHERE facture_id = '115_182';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2024-01-19' WHERE affaire_id = 182;
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-21', motif_annulation = 'réalisation ratée' WHERE affaire_id = 182;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (183, 277, 1, 3, '2023-07-17', '324220230183');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-29', date_etude = '2023-07-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 183;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (184, 72, 1, 3, '2023-11-14', '324220230184');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-20', date_etude = '2023-12-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 184;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (185, 279, 1, 4, '2022-04-23', '324320220185');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-01' WHERE affaire_id = 185;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('279_185', 185, '2022-05-07', '2022-06-07', '25965', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-17', motif_annulation = 'non paiement coté client' WHERE affaire_id = 185;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (185, 185, NULL, 'non reussi', '2022-05-17');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (186, 268, 1, 5, '2023-05-25', '324420230186');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-14', date_etude = '2023-06-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 186;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (187, 243, 1, 3, '2023-07-22', '324220230187');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-15' WHERE affaire_id = 187;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('243_187', 187, '2023-09-17', '2023-10-17', '3049', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-25', motif_annulation = 'non paiement coté client' WHERE affaire_id = 187;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (187, 187, NULL, 'non reussi', '2023-09-25');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (188, 34, 1, 3, '2022-03-01', '324220220188');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-23', date_etude = '2022-04-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 188;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (189, 123, 1, 5, '2023-09-29', '324420230189');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-13' WHERE affaire_id = 189;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('123_189', 189, '2023-11-17', '2023-12-17', '20781', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 189;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-21' WHERE facture_id = '123_189';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-25', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 189;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (189, '123_189', '2023-11-27', '20781');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (190, 250, 1, 1, '2022-11-29', '324020220190');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-31', date_etude = '2022-12-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 190;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (191, 211, 1, 4, '2022-06-11', '324320220191');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-27' WHERE affaire_id = 191;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('211_191', 191, '2022-07-30', '2022-08-30', '398', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-05', motif_annulation = 'non paiement coté client' WHERE affaire_id = 191;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (191, 191, NULL, 'non reussi', '2022-08-05');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (192, 293, 1, 1, '2023-08-29', '324020230192');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-07' WHERE affaire_id = 192;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('293_192', 192, '2023-09-16', '2023-10-16', '29881', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-25', motif_annulation = 'non paiement coté client' WHERE affaire_id = 192;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (192, 192, NULL, 'non reussi', '2023-09-25');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (193, 57, 1, 3, '2023-04-03', '324220230193');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-10', date_etude = '2023-05-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 193;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (194, 6, 1, 5, '2023-04-16', '324420230194');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-16', date_etude = '2023-05-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 194;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (195, 158, 1, 2, '2022-08-29', '324120220195');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-29' WHERE affaire_id = 195;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('158_195', 195, '2022-11-07', '2022-12-07', '26810', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 195;
UPDATE Facture SET status = 'paye', date_paiement = '2022-11-17' WHERE facture_id = '158_195';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-20', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 195;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (195, '158_195', '2022-11-23', '26810');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (196, 241, 1, 4, '2023-04-30', '324320230196');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-16', date_etude = '2023-05-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 196;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (197, 171, 1, 3, '2022-11-13', '324220220197');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-10', date_etude = '2022-12-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 197;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (198, 218, 1, 2, '2023-11-08', '324120230198');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-13', date_etude = '2023-12-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 198;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (199, 73, 1, 5, '2023-04-05', '324420230199');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-09', date_etude = '2023-05-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 199;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (200, 87, 1, 2, '2023-10-16', '324120230200');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-23' WHERE affaire_id = 200;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('87_200', 200, '2023-10-26', '2023-11-26', '23189', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 200;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-05' WHERE facture_id = '87_200';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-07', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 200;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (200, '87_200', '2023-11-12', '23189');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (201, 122, 1, 5, '2023-07-03', '324420230201');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-12', date_etude = '2023-08-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 201;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (202, 99, 1, 1, '2022-12-20', '324020220202');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-08', date_etude = '2023-01-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 202;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (203, 291, 1, 5, '2023-11-14', '324420230203');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-01' WHERE affaire_id = 203;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('291_203', 203, '2023-12-03', '2024-01-03', '12683', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-12', motif_annulation = 'non paiement coté client' WHERE affaire_id = 203;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (203, 203, NULL, 'non reussi', '2023-12-12');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (204, 110, 1, 3, '2022-03-28', '324220220204');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-29', date_etude = '2022-03-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 204;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (205, 92, 1, 4, '2023-03-17', '324320230205');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-24' WHERE affaire_id = 205;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('92_205', 205, '2023-06-30', '2023-07-30', '28865', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 205;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (205, 205, NULL, 'non reussi', '2023-07-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (206, 140, 1, 3, '2023-05-26', '324220230206');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-16' WHERE affaire_id = 206;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('140_206', 206, '2023-08-19', '2023-09-19', '9402', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 206;
UPDATE Facture SET status = 'paye', date_paiement = '2023-08-26' WHERE facture_id = '140_206';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-08-31' WHERE affaire_id = 206;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-09-02' WHERE affaire_id = 206;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 206;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (207, 69, 1, 2, '2023-04-06', '324120230207');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-07', date_etude = '2023-05-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 207;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (208, 212, 1, 2, '2023-04-26', '324120230208');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-13', date_etude = '2023-06-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 208;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (209, 274, 1, 3, '2023-06-23', '324220230209');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-28', date_etude = '2023-08-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 209;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (210, 254, 1, 2, '2022-12-17', '324120220210');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-09' WHERE affaire_id = 210;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('254_210', 210, '2023-01-15', '2023-02-15', '29250', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-23', motif_annulation = 'non paiement coté client' WHERE affaire_id = 210;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (210, 210, NULL, 'non reussi', '2023-01-23');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (211, 267, 1, 4, '2022-08-15', '324320220211');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-09' WHERE affaire_id = 211;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('267_211', 211, '2022-09-19', '2022-10-19', '22023', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 211;
UPDATE Facture SET status = 'paye', date_paiement = '2022-09-27' WHERE facture_id = '267_211';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-28', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 211;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (211, '267_211', '2022-10-02', '22023');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (212, 68, 1, 1, '2022-10-01', '324020220212');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-16' WHERE affaire_id = 212;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('68_212', 212, '2022-11-17', '2022-12-17', '12403', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 212;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (212, 212, NULL, 'non reussi', '2022-11-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (213, 205, 1, 1, '2022-06-10', '324020220213');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-16', date_etude = '2022-07-14',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 213;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (214, 112, 1, 4, '2023-05-23', '324320230214');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-07' WHERE affaire_id = 214;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('112_214', 214, '2023-08-16', '2023-09-16', '3159', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-17', motif_annulation = 'non paiement coté client' WHERE affaire_id = 214;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (214, 214, NULL, 'non reussi', '2023-08-17');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (215, 272, 1, 3, '2023-06-01', '324220230215');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-17', date_etude = '2023-07-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 215;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (216, 140, 1, 1, '2022-04-03', '324020220216');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-11' WHERE affaire_id = 216;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('140_216', 216, '2022-07-21', '2022-08-21', '15177', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 216;
UPDATE Facture SET status = 'paye', date_paiement = '2022-07-25' WHERE facture_id = '140_216';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-07-27' WHERE affaire_id = 216;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-07-29' WHERE affaire_id = 216;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 216;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (217, 79, 1, 4, '2023-03-30', '324320230217');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-28' WHERE affaire_id = 217;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('79_217', 217, '2023-07-03', '2023-08-03', '24795', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 217;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (217, 217, NULL, 'non reussi', '2023-07-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (218, 55, 1, 2, '2022-12-16', '324120220218');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-19', date_etude = '2023-01-03',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 218;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (219, 78, 1, 1, '2022-05-05', '324020220219');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-30' WHERE affaire_id = 219;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('78_219', 219, '2022-06-06', '2022-07-06', '25564', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 219;
UPDATE Facture SET status = 'paye', date_paiement = '2022-06-13' WHERE facture_id = '78_219';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-16', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 219;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (219, '78_219', '2022-06-20', '25564');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (220, 111, 1, 4, '2023-06-29', '324320230220');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-08', date_etude = '2023-07-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 220;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (221, 179, 1, 2, '2023-09-23', '324120230221');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-12', date_etude = '2023-10-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 221;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (222, 90, 1, 4, '2023-08-26', '324320230222');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-03', date_etude = '2023-10-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 222;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (223, 107, 1, 4, '2022-08-23', '324320220223');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-15', date_etude = '2022-09-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 223;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (224, 132, 1, 3, '2023-03-05', '324220230224');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-29', date_etude = '2023-03-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 224;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (225, 121, 1, 4, '2022-08-05', '324320220225');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-17', date_etude = '2022-09-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 225;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (226, 70, 1, 5, '2023-08-23', '324420230226');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-06' WHERE affaire_id = 226;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('70_226', 226, '2023-09-09', '2023-10-09', '14738', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-18', motif_annulation = 'non paiement coté client' WHERE affaire_id = 226;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (226, 226, NULL, 'non reussi', '2023-09-18');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (227, 70, 1, 5, '2023-09-23', '324420230227');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-11' WHERE affaire_id = 227;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('70_227', 227, '2023-12-20', '2024-01-20', '22861', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 227;
UPDATE Facture SET status = 'paye', date_paiement = '2023-12-23' WHERE facture_id = '70_227';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-12-27' WHERE affaire_id = 227;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-29', motif_annulation = 'réalisation ratée' WHERE affaire_id = 227;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (228, 99, 1, 4, '2023-04-01', '324320230228');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-24', date_etude = '2023-05-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 228;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (229, 290, 1, 4, '2022-06-19', '324320220229');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-11', date_etude = '2022-07-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 229;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (230, 16, 1, 1, '2023-06-21', '324020230230');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-26' WHERE affaire_id = 230;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('16_230', 230, '2023-08-30', '2023-09-30', '27577', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-04', motif_annulation = 'non paiement coté client' WHERE affaire_id = 230;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (230, 230, NULL, 'non reussi', '2023-09-04');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (231, 63, 1, 5, '2023-08-20', '324420230231');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-02', date_etude = '2023-10-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 231;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (232, 107, 1, 1, '2023-04-17', '324020230232');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-26' WHERE affaire_id = 232;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('107_232', 232, '2023-06-03', '2023-07-03', '11314', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 232;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (232, 232, NULL, 'non reussi', '2023-06-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (233, 279, 1, 5, '2023-12-07', '324420230233');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-24' WHERE affaire_id = 233;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('279_233', 233, '2024-02-03', '2024-03-03', '22996', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 233;
UPDATE Facture SET status = 'paye', date_paiement = '2024-02-06' WHERE facture_id = '279_233';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2024-02-07' WHERE affaire_id = 233;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2024-02-09' WHERE affaire_id = 233;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 233;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (234, 226, 1, 4, '2023-05-18', '324320230234');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-04', date_etude = '2023-06-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 234;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (235, 126, 1, 2, '2022-12-14', '324120220235');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-07' WHERE affaire_id = 235;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('126_235', 235, '2023-02-12', '2023-03-12', '3150', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 235;
UPDATE Facture SET status = 'paye', date_paiement = '2023-02-18' WHERE facture_id = '126_235';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-02-20' WHERE affaire_id = 235;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-02-21' WHERE affaire_id = 235;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 235;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (236, 117, 1, 3, '2023-04-24', '324220230236');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-25', date_etude = '2023-05-13',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 236;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (237, 99, 1, 4, '2023-11-27', '324320230237');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-26', date_etude = '2023-12-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 237;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (238, 74, 1, 4, '2022-07-06', '324320220238');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-09' WHERE affaire_id = 238;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('74_238', 238, '2022-10-14', '2022-11-14', '19016', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-17', motif_annulation = 'non paiement coté client' WHERE affaire_id = 238;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (238, 238, NULL, 'non reussi', '2022-10-17');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (239, 66, 1, 5, '2023-11-02', '324420230239');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-17' WHERE affaire_id = 239;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('66_239', 239, '2023-12-22', '2024-01-22', '32711', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-01', motif_annulation = 'non paiement coté client' WHERE affaire_id = 239;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (239, 239, NULL, 'non reussi', '2024-01-01');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (240, 120, 1, 5, '2022-10-11', '324420220240');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-30', date_etude = '2022-11-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 240;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (241, 40, 1, 1, '2022-04-23', '324020220241');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-08' WHERE affaire_id = 241;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('40_241', 241, '2022-05-16', '2022-06-16', '31838', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 241;
UPDATE Facture SET status = 'paye', date_paiement = '2022-05-23' WHERE facture_id = '40_241';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-05-24' WHERE affaire_id = 241;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-29', motif_annulation = 'réalisation ratée' WHERE affaire_id = 241;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (242, 175, 1, 2, '2022-02-10', '324120220242');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-02', date_etude = '2022-03-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 242;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (243, 210, 1, 4, '2022-06-23', '324320220243');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-22', date_etude = '2022-07-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 243;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (244, 11, 1, 5, '2022-09-03', '324420220244');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-18' WHERE affaire_id = 244;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('11_244', 244, '2022-10-22', '2022-11-22', '11618', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 244;
UPDATE Facture SET status = 'paye', date_paiement = '2022-11-01' WHERE facture_id = '11_244';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-05', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 244;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (244, '11_244', '2022-11-10', '11618');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (245, 244, 1, 3, '2022-01-23', '324220220245');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-13' WHERE affaire_id = 245;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('244_245', 245, '2022-03-14', '2022-04-14', '1575', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 245;
UPDATE Facture SET status = 'paye', date_paiement = '2022-03-15' WHERE facture_id = '244_245';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-03-18' WHERE affaire_id = 245;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-20', motif_annulation = 'réalisation ratée' WHERE affaire_id = 245;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (246, 97, 1, 3, '2022-04-06', '324220220246');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-22', date_etude = '2022-04-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 246;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (247, 72, 1, 5, '2022-10-29', '324420220247');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-09' WHERE affaire_id = 247;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('72_247', 247, '2022-11-15', '2022-12-15', '12977', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 247;
UPDATE Facture SET status = 'paye', date_paiement = '2022-11-22' WHERE facture_id = '72_247';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-11-26' WHERE affaire_id = 247;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-30', motif_annulation = 'réalisation ratée' WHERE affaire_id = 247;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (248, 148, 1, 5, '2022-02-20', '324420220248');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-04', date_etude = '2022-02-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 248;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (249, 129, 1, 4, '2023-11-21', '324320230249');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-07-20', date_etude = '2024-01-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 249;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (250, 102, 1, 3, '2022-08-13', '324220220250');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-11' WHERE affaire_id = 250;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('102_250', 250, '2022-11-21', '2022-12-21', '25075', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 250;
UPDATE Facture SET status = 'paye', date_paiement = '2022-11-24' WHERE facture_id = '102_250';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-25', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 250;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (250, '102_250', '2022-11-30', '25075');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (251, 28, 1, 3, '2023-06-24', '324220230251');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-28', date_etude = '2023-08-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 251;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (252, 78, 1, 5, '2022-05-11', '324420220252');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-17' WHERE affaire_id = 252;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('78_252', 252, '2022-05-27', '2022-06-27', '23989', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-30', motif_annulation = 'non paiement coté client' WHERE affaire_id = 252;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (252, 252, NULL, 'non reussi', '2022-05-30');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (253, 187, 1, 5, '2023-01-18', '324420230253');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-14' WHERE affaire_id = 253;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('187_253', 253, '2023-04-23', '2023-05-23', '21256', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 253;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-29' WHERE facture_id = '187_253';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-05-04' WHERE affaire_id = 253;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-06', motif_annulation = 'réalisation ratée' WHERE affaire_id = 253;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (254, 175, 1, 1, '2022-08-31', '324020220254');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-03', date_etude = '2022-10-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 254;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (255, 91, 1, 1, '2023-10-09', '324020230255');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-24', date_etude = '2023-11-05',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 255;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (256, 172, 1, 2, '2022-05-13', '324120220256');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-06' WHERE affaire_id = 256;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('172_256', 256, '2022-07-16', '2022-08-16', '1761', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 256;
UPDATE Facture SET status = 'paye', date_paiement = '2022-07-17' WHERE facture_id = '172_256';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-07-20' WHERE affaire_id = 256;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-07-23' WHERE affaire_id = 256;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 256;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (257, 86, 1, 5, '2022-10-16', '324420220257');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-22', date_etude = '2022-10-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 257;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (258, 49, 1, 3, '2023-11-28', '324220230258');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-29' WHERE affaire_id = 258;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('49_258', 258, '2023-11-30', '2023-12-30', '8353', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 258;
UPDATE Facture SET status = 'paye', date_paiement = '2023-12-01' WHERE facture_id = '49_258';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-12-04' WHERE affaire_id = 258;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-12-09' WHERE affaire_id = 258;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 258;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (259, 14, 1, 5, '2022-02-10', '324420220259');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-02' WHERE affaire_id = 259;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('14_259', 259, '2022-04-11', '2022-05-11', '6167', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-15', motif_annulation = 'non paiement coté client' WHERE affaire_id = 259;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (259, 259, NULL, 'non reussi', '2022-04-15');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (260, 299, 1, 5, '2022-03-13', '324420220260');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-15' WHERE affaire_id = 260;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('299_260', 260, '2022-03-23', '2022-04-23', '20286', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-27', motif_annulation = 'non paiement coté client' WHERE affaire_id = 260;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (260, 260, NULL, 'non reussi', '2022-03-27');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (261, 152, 1, 3, '2022-06-19', '324220220261');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-01', date_etude = '2022-07-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 261;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (262, 287, 1, 5, '2022-10-03', '324420220262');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-07', date_etude = '2022-10-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 262;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (263, 41, 1, 3, '2022-08-21', '324220220263');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-13', date_etude = '2022-10-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 263;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (264, 202, 1, 3, '2022-01-25', '324220220264');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-21' WHERE affaire_id = 264;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('202_264', 264, '2022-03-30', '2022-04-30', '2818', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 264;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-04' WHERE facture_id = '202_264';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-08', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 264;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (264, '202_264', '2022-04-11', '2818');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (265, 107, 1, 5, '2022-03-02', '324420220265');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-05' WHERE affaire_id = 265;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('107_265', 265, '2022-05-12', '2022-06-12', '23093', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 265;
UPDATE Facture SET status = 'paye', date_paiement = '2022-05-17' WHERE facture_id = '107_265';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-05-20' WHERE affaire_id = 265;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-05-25' WHERE affaire_id = 265;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 265;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (266, 118, 1, 2, '2022-04-22', '324120220266');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-10' WHERE affaire_id = 266;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('118_266', 266, '2022-05-19', '2022-06-19', '8087', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-25', motif_annulation = 'non paiement coté client' WHERE affaire_id = 266;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (266, 266, NULL, 'non reussi', '2022-05-25');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (267, 149, 1, 3, '2023-02-24', '324220230267');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-20' WHERE affaire_id = 267;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('149_267', 267, '2023-04-25', '2023-05-25', '28460', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 267;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-27' WHERE facture_id = '149_267';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-01', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 267;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (267, '149_267', '2023-05-04', '28460');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (268, 177, 1, 5, '2022-09-13', '324420220268');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-30' WHERE affaire_id = 268;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('177_268', 268, '2022-11-08', '2022-12-08', '7049', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-12', motif_annulation = 'non paiement coté client' WHERE affaire_id = 268;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (268, 268, NULL, 'non reussi', '2022-11-12');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (269, 45, 1, 3, '2023-08-27', '324220230269');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-15' WHERE affaire_id = 269;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('45_269', 269, '2023-11-22', '2023-12-22', '30667', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-02', motif_annulation = 'non paiement coté client' WHERE affaire_id = 269;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (269, 269, NULL, 'non reussi', '2023-12-02');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (270, 196, 1, 5, '2023-04-24', '324420230270');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-13', date_etude = '2023-06-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 270;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (271, 39, 1, 5, '2023-06-29', '324420230271');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-31' WHERE affaire_id = 271;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('39_271', 271, '2023-08-02', '2023-09-02', '13540', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 271;
UPDATE Facture SET status = 'paye', date_paiement = '2023-08-04' WHERE facture_id = '39_271';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-08-08' WHERE affaire_id = 271;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-08-09' WHERE affaire_id = 271;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 271;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (272, 279, 1, 3, '2023-07-08', '324220230272');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-18' WHERE affaire_id = 272;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('279_272', 272, '2023-07-23', '2023-08-23', '25212', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 272;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-31' WHERE facture_id = '279_272';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-08-04' WHERE affaire_id = 272;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-08', motif_annulation = 'réalisation ratée' WHERE affaire_id = 272;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (273, 193, 1, 3, '2023-04-29', '324220230273');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-01' WHERE affaire_id = 273;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('193_273', 273, '2023-06-02', '2023-07-02', '1274', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 273;
UPDATE Facture SET status = 'paye', date_paiement = '2023-06-03' WHERE facture_id = '193_273';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-06', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 273;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (273, '193_273', '2023-06-07', '1274');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (274, 298, 1, 4, '2022-04-21', '324320220274');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-16', date_etude = '2022-05-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 274;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (275, 135, 1, 5, '2023-03-20', '324420230275');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-10', date_etude = '2023-04-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 275;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (276, 198, 1, 1, '2023-07-12', '324020230276');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-28' WHERE affaire_id = 276;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('198_276', 276, '2023-08-31', '2023-10-01', '32192', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-09', motif_annulation = 'non paiement coté client' WHERE affaire_id = 276;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (276, 276, NULL, 'non reussi', '2023-09-09');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (277, 106, 1, 5, '2022-03-25', '324420220277');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-08' WHERE affaire_id = 277;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('106_277', 277, '2022-04-15', '2022-05-15', '24346', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-23', motif_annulation = 'non paiement coté client' WHERE affaire_id = 277;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (277, 277, NULL, 'non reussi', '2022-04-23');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (278, 2, 1, 2, '2023-04-21', '324120230278');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-17', date_etude = '2023-06-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 278;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (279, 171, 1, 5, '2022-11-04', '324420220279');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-07' WHERE affaire_id = 279;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('171_279', 279, '2022-11-16', '2022-12-16', '28594', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 279;
UPDATE Facture SET status = 'paye', date_paiement = '2022-11-17' WHERE facture_id = '171_279';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-22', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 279;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (279, '171_279', '2022-11-23', '28594');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (280, 94, 1, 3, '2022-08-21', '324220220280');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-26' WHERE affaire_id = 280;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('94_280', 280, '2022-08-30', '2022-09-30', '7868', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 280;
UPDATE Facture SET status = 'paye', date_paiement = '2022-09-06' WHERE facture_id = '94_280';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-09-08' WHERE affaire_id = 280;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-10', motif_annulation = 'réalisation ratée' WHERE affaire_id = 280;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (281, 53, 1, 5, '2023-09-13', '324420230281');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-07', date_etude = '2023-09-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 281;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (282, 259, 1, 2, '2023-06-08', '324120230282');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-05' WHERE affaire_id = 282;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('259_282', 282, '2023-08-09', '2023-09-09', '26311', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-15', motif_annulation = 'non paiement coté client' WHERE affaire_id = 282;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (282, 282, NULL, 'non reussi', '2023-08-15');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (283, 289, 1, 4, '2023-04-27', '324320230283');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-21' WHERE affaire_id = 283;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('289_283', 283, '2023-06-28', '2023-07-28', '11986', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 283;
UPDATE Facture SET status = 'paye', date_paiement = '2023-06-30' WHERE facture_id = '289_283';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-07-01' WHERE affaire_id = 283;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-07-02' WHERE affaire_id = 283;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 283;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (284, 22, 1, 1, '2022-01-21', '324020220284');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-26', date_etude = '2022-02-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 284;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (285, 62, 1, 3, '2023-01-13', '324220230285');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-02' WHERE affaire_id = 285;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('62_285', 285, '2023-02-12', '2023-03-12', '11882', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 285;
UPDATE Facture SET status = 'paye', date_paiement = '2023-02-19' WHERE facture_id = '62_285';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-23', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 285;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (285, '62_285', '2023-02-28', '11882');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (286, 265, 1, 5, '2023-10-01', '324420230286');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-09' WHERE affaire_id = 286;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('265_286', 286, '2023-10-12', '2023-11-12', '22350', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 286;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (286, 286, NULL, 'non reussi', '2023-10-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (287, 5, 1, 4, '2023-05-30', '324320230287');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-15' WHERE affaire_id = 287;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('5_287', 287, '2023-07-25', '2023-08-25', '29401', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-04', motif_annulation = 'non paiement coté client' WHERE affaire_id = 287;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (287, 287, NULL, 'non reussi', '2023-08-04');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (288, 144, 1, 4, '2023-03-19', '324320230288');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-05' WHERE affaire_id = 288;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('144_288', 288, '2023-04-15', '2023-05-15', '9596', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 288;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-23' WHERE facture_id = '144_288';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-04-26' WHERE affaire_id = 288;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-04-29' WHERE affaire_id = 288;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 288;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (289, 283, 1, 1, '2023-04-29', '324020230289');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-06' WHERE affaire_id = 289;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('283_289', 289, '2023-05-12', '2023-06-12', '12899', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 289;
UPDATE Facture SET status = 'paye', date_paiement = '2023-05-16' WHERE facture_id = '283_289';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-05-17' WHERE affaire_id = 289;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-20', motif_annulation = 'réalisation ratée' WHERE affaire_id = 289;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (290, 118, 1, 5, '2022-06-10', '324420220290');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-08' WHERE affaire_id = 290;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('118_290', 290, '2022-09-14', '2022-10-14', '16030', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-18', motif_annulation = 'non paiement coté client' WHERE affaire_id = 290;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (290, 290, NULL, 'non reussi', '2022-09-18');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (291, 122, 1, 3, '2023-08-08', '324220230291');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-28' WHERE affaire_id = 291;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('122_291', 291, '2023-10-03', '2023-11-03', '5663', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-13', motif_annulation = 'non paiement coté client' WHERE affaire_id = 291;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (291, 291, NULL, 'non reussi', '2023-10-13');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (292, 247, 1, 3, '2022-07-28', '324220220292');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-27', date_etude = '2022-09-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 292;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (293, 276, 1, 1, '2022-06-24', '324020220293');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-14', date_etude = '2022-08-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 293;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (294, 34, 1, 2, '2023-09-14', '324120230294');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-08' WHERE affaire_id = 294;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('34_294', 294, '2023-12-12', '2024-01-12', '20590', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 294;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (294, 294, NULL, 'non reussi', '2023-12-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (295, 42, 1, 2, '2023-08-19', '324120230295');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-25', date_etude = '2023-09-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 295;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (296, 150, 1, 3, '2022-11-02', '324220220296');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-30', date_etude = '2022-12-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 296;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (297, 241, 1, 5, '2023-07-19', '324420230297');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-22', date_etude = '2023-07-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 297;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (298, 159, 1, 2, '2022-01-06', '324120220298');
UPDATE Affaire SET status_id = 2, date_etude = '2022-01-31' WHERE affaire_id = 298;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('159_298', 298, '2022-02-02', '2022-03-02', '8794', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-02-07', motif_annulation = 'non paiement coté client' WHERE affaire_id = 298;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (298, 298, NULL, 'non reussi', '2022-02-07');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (299, 185, 1, 5, '2022-07-14', '324420220299');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-07' WHERE affaire_id = 299;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('185_299', 299, '2022-10-09', '2022-11-09', '12304', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 299;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-10' WHERE facture_id = '185_299';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-14', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 299;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (299, '185_299', '2022-10-15', '12304');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (300, 34, 1, 1, '2022-10-30', '324020220300');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-13', date_etude = '2022-11-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 300;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (301, 194, 1, 5, '2023-02-21', '324420230301');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-31', date_etude = '2023-04-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 301;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (302, 165, 1, 4, '2022-04-30', '324320220302');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-20', date_etude = '2022-05-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 302;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (303, 212, 1, 4, '2022-07-05', '324320220303');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-21' WHERE affaire_id = 303;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('212_303', 303, '2022-09-29', '2022-10-29', '12331', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 303;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-01' WHERE facture_id = '212_303';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-03', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 303;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (303, '212_303', '2022-10-04', '12331');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (304, 165, 1, 4, '2022-06-23', '324320220304');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-21', date_etude = '2022-07-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 304;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (305, 88, 1, 4, '2023-05-14', '324320230305');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-04', date_etude = '2023-05-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 305;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (306, 53, 1, 5, '2022-08-27', '324420220306');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-11' WHERE affaire_id = 306;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('53_306', 306, '2022-11-20', '2022-12-20', '23661', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-21', motif_annulation = 'non paiement coté client' WHERE affaire_id = 306;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (306, 306, NULL, 'non reussi', '2022-11-21');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (307, 7, 1, 2, '2022-05-13', '324120220307');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-16', date_etude = '2022-06-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 307;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (308, 276, 1, 2, '2023-12-12', '324120230308');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-06-18', date_etude = '2023-12-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 308;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (309, 198, 1, 2, '2023-05-09', '324120230309');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-09', date_etude = '2023-06-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 309;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (310, 61, 1, 5, '2023-09-03', '324420230310');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-05' WHERE affaire_id = 310;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('61_310', 310, '2023-11-13', '2023-12-13', '3708', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 310;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-14' WHERE facture_id = '61_310';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-16', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 310;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (310, '61_310', '2023-11-19', '3708');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (311, 249, 1, 3, '2022-04-13', '324220220311');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-30', date_etude = '2022-06-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 311;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (312, 236, 1, 2, '2023-06-28', '324120230312');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-27', date_etude = '2023-07-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 312;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (313, 42, 1, 2, '2023-11-13', '324120230313');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-24' WHERE affaire_id = 313;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('42_313', 313, '2024-01-28', '2024-02-28', '19389', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-05', motif_annulation = 'non paiement coté client' WHERE affaire_id = 313;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (313, 313, NULL, 'non reussi', '2024-02-05');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (314, 23, 1, 3, '2022-08-01', '324220220314');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-24', date_etude = '2022-09-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 314;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (315, 130, 1, 1, '2023-01-04', '324020230315');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-01', date_etude = '2023-02-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 315;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (316, 229, 1, 2, '2022-05-26', '324120220316');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-09' WHERE affaire_id = 316;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('229_316', 316, '2022-06-16', '2022-07-16', '20022', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-22', motif_annulation = 'non paiement coté client' WHERE affaire_id = 316;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (316, 316, NULL, 'non reussi', '2022-06-22');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (317, 123, 1, 3, '2023-11-27', '324220230317');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-18' WHERE affaire_id = 317;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('123_317', 317, '2024-01-27', '2024-02-27', '31359', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-01', motif_annulation = 'non paiement coté client' WHERE affaire_id = 317;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (317, 317, NULL, 'non reussi', '2024-02-01');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (318, 76, 1, 4, '2022-02-18', '324320220318');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-07', date_etude = '2022-03-03',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 318;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (319, 129, 1, 1, '2022-06-01', '324020220319');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-20', date_etude = '2022-07-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 319;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (320, 127, 1, 3, '2023-11-25', '324220230320');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-14' WHERE affaire_id = 320;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('127_320', 320, '2023-12-15', '2024-01-15', '345', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-25', motif_annulation = 'non paiement coté client' WHERE affaire_id = 320;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (320, 320, NULL, 'non reussi', '2023-12-25');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (321, 293, 1, 1, '2023-05-09', '324020230321');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-15' WHERE affaire_id = 321;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('293_321', 321, '2023-08-16', '2023-09-16', '21885', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 321;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (321, 321, NULL, 'non reussi', '2023-08-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (322, 71, 1, 1, '2023-04-28', '324020230322');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-19', date_etude = '2023-06-03',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 322;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (323, 271, 1, 1, '2023-09-09', '324020230323');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-01', date_etude = '2023-11-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 323;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (324, 159, 1, 1, '2023-08-11', '324020230324');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-08', date_etude = '2023-09-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 324;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (325, 84, 1, 4, '2022-08-04', '324320220325');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-01', date_etude = '2022-09-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 325;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (326, 244, 1, 2, '2023-11-06', '324120230326');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-09' WHERE affaire_id = 326;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('244_326', 326, '2023-11-14', '2023-12-14', '32273', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-15', motif_annulation = 'non paiement coté client' WHERE affaire_id = 326;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (326, 326, NULL, 'non reussi', '2023-11-15');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (327, 203, 1, 3, '2022-05-03', '324220220327');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-30' WHERE affaire_id = 327;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('203_327', 327, '2022-06-02', '2022-07-02', '30333', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 327;
UPDATE Facture SET status = 'paye', date_paiement = '2022-06-06' WHERE facture_id = '203_327';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-06-10' WHERE affaire_id = 327;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-06-11' WHERE affaire_id = 327;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 327;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (328, 28, 1, 5, '2022-07-09', '324420220328');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-06' WHERE affaire_id = 328;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('28_328', 328, '2022-10-11', '2022-11-11', '4014', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-13', motif_annulation = 'non paiement coté client' WHERE affaire_id = 328;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (328, 328, NULL, 'non reussi', '2022-10-13');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (329, 268, 1, 4, '2022-09-21', '324320220329');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-10' WHERE affaire_id = 329;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('268_329', 329, '2022-12-16', '2023-01-16', '7438', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-25', motif_annulation = 'non paiement coté client' WHERE affaire_id = 329;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (329, 329, NULL, 'non reussi', '2022-12-25');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (330, 140, 1, 4, '2022-05-02', '324320220330');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-03', date_etude = '2022-05-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 330;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (331, 64, 1, 4, '2022-12-21', '324320220331');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-26', date_etude = '2023-02-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 331;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (332, 294, 1, 2, '2023-12-07', '324120230332');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-05', date_etude = '2024-02-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 332;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (333, 24, 1, 3, '2023-01-20', '324220230333');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-15', date_etude = '2023-01-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 333;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (334, 129, 1, 4, '2022-08-21', '324320220334');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-04', date_etude = '2022-09-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 334;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (335, 140, 1, 1, '2022-11-10', '324020220335');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-08', date_etude = '2022-12-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 335;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (336, 69, 1, 2, '2022-11-13', '324120220336');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-24' WHERE affaire_id = 336;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('69_336', 336, '2022-12-26', '2023-01-26', '18534', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 336;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-28' WHERE facture_id = '69_336';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-29', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 336;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (336, '69_336', '2023-01-02', '18534');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (337, 254, 1, 4, '2022-04-09', '324320220337');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-16' WHERE affaire_id = 337;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('254_337', 337, '2022-04-17', '2022-05-17', '25508', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 337;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (337, 337, NULL, 'non reussi', '2022-04-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (338, 136, 1, 2, '2022-05-26', '324120220338');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-18', date_etude = '2022-07-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 338;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (339, 224, 1, 2, '2023-12-27', '324120230339');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-13', date_etude = '2024-01-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 339;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (340, 270, 1, 1, '2023-09-14', '324020230340');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-28', date_etude = '2023-10-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 340;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (341, 57, 1, 5, '2023-04-08', '324420230341');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-14' WHERE affaire_id = 341;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('57_341', 341, '2023-04-22', '2023-05-22', '27668', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 341;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-27' WHERE facture_id = '57_341';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-01', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 341;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (341, '57_341', '2023-05-05', '27668');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (342, 76, 1, 5, '2023-01-21', '324420230342');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-24', date_etude = '2023-02-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 342;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (343, 116, 1, 5, '2022-06-27', '324420220343');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-29' WHERE affaire_id = 343;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('116_343', 343, '2022-10-07', '2022-11-07', '12907', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 343;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-12' WHERE facture_id = '116_343';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-16', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 343;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (343, '116_343', '2022-10-19', '12907');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (344, 296, 1, 5, '2022-12-29', '324420220344');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-11', date_etude = '2023-01-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 344;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (345, 280, 1, 4, '2023-08-28', '324320230345');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-08' WHERE affaire_id = 345;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('280_345', 345, '2023-10-11', '2023-11-11', '24134', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-13', motif_annulation = 'non paiement coté client' WHERE affaire_id = 345;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (345, 345, NULL, 'non reussi', '2023-10-13');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (346, 290, 1, 5, '2023-10-03', '324420230346');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-12', date_etude = '2023-11-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 346;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (347, 34, 1, 2, '2023-08-31', '324120230347');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-14' WHERE affaire_id = 347;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('34_347', 347, '2023-11-15', '2023-12-15', '21353', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 347;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-23' WHERE facture_id = '34_347';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-11-28' WHERE affaire_id = 347;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-02', motif_annulation = 'réalisation ratée' WHERE affaire_id = 347;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (348, 251, 1, 4, '2023-04-24', '324320230348');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-16', date_etude = '2023-05-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 348;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (349, 96, 1, 3, '2023-11-13', '324220230349');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-11' WHERE affaire_id = 349;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('96_349', 349, '2023-12-12', '2024-01-12', '10085', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-15', motif_annulation = 'non paiement coté client' WHERE affaire_id = 349;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (349, 349, NULL, 'non reussi', '2023-12-15');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (350, 257, 1, 5, '2023-03-17', '324420230350');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-04', date_etude = '2023-04-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 350;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (351, 220, 1, 3, '2023-08-26', '324220230351');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-06', date_etude = '2023-10-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 351;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (352, 76, 1, 5, '2022-09-09', '324420220352');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-14', date_etude = '2022-11-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 352;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (353, 188, 1, 1, '2023-11-19', '324020230353');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-26', date_etude = '2023-11-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 353;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (354, 157, 1, 4, '2022-06-30', '324320220354');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-11' WHERE affaire_id = 354;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('157_354', 354, '2022-07-15', '2022-08-15', '1272', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 354;
UPDATE Facture SET status = 'paye', date_paiement = '2022-07-24' WHERE facture_id = '157_354';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-07-26' WHERE affaire_id = 354;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-07-28' WHERE affaire_id = 354;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 354;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (355, 69, 1, 4, '2023-03-14', '324320230355');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-10' WHERE affaire_id = 355;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('69_355', 355, '2023-04-16', '2023-05-16', '23350', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 355;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-22' WHERE facture_id = '69_355';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-04-26' WHERE affaire_id = 355;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-04-30' WHERE affaire_id = 355;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 355;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (356, 172, 1, 1, '2022-07-30', '324020220356');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-03' WHERE affaire_id = 356;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('172_356', 356, '2022-09-09', '2022-10-09', '1928', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-14', motif_annulation = 'non paiement coté client' WHERE affaire_id = 356;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (356, 356, NULL, 'non reussi', '2022-09-14');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (357, 45, 1, 1, '2022-08-12', '324020220357');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-28', date_etude = '2022-08-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 357;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (358, 3, 1, 3, '2022-07-30', '324220220358');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-04', date_etude = '2022-08-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 358;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (359, 115, 1, 3, '2022-05-08', '324220220359');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-19', date_etude = '2022-07-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 359;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (360, 284, 1, 5, '2023-10-16', '324420230360');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-19' WHERE affaire_id = 360;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('284_360', 360, '2023-10-22', '2023-11-22', '29816', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 360;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-25' WHERE facture_id = '284_360';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-10-29' WHERE affaire_id = 360;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-10-31' WHERE affaire_id = 360;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 360;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (361, 117, 1, 1, '2022-09-18', '324020220361');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-17', date_etude = '2022-11-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 361;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (362, 158, 1, 3, '2023-10-17', '324220230362');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-26', date_etude = '2023-11-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 362;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (363, 63, 1, 4, '2023-10-25', '324320230363');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-03', date_etude = '2023-10-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 363;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (364, 57, 1, 3, '2022-04-18', '324220220364');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-14' WHERE affaire_id = 364;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('57_364', 364, '2022-05-21', '2022-06-21', '25869', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-22', motif_annulation = 'non paiement coté client' WHERE affaire_id = 364;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (364, 364, NULL, 'non reussi', '2022-05-22');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (365, 146, 1, 5, '2023-02-04', '324420230365');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-13' WHERE affaire_id = 365;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('146_365', 365, '2023-05-19', '2023-06-19', '8116', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 365;
UPDATE Facture SET status = 'paye', date_paiement = '2023-05-27' WHERE facture_id = '146_365';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-05-31' WHERE affaire_id = 365;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-06-03' WHERE affaire_id = 365;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 365;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (366, 73, 1, 1, '2023-08-08', '324020230366');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-09' WHERE affaire_id = 366;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('73_366', 366, '2023-11-16', '2023-12-16', '25175', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 366;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-26' WHERE facture_id = '73_366';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-01', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 366;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (366, '73_366', '2023-12-06', '25175');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (367, 231, 1, 2, '2022-12-27', '324120220367');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-16', date_etude = '2023-02-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 367;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (368, 296, 1, 5, '2023-12-26', '324420230368');
UPDATE Affaire SET status_id = 2, date_etude = '2024-03-21' WHERE affaire_id = 368;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('296_368', 368, '2024-03-22', '2024-04-22', '25925', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 368;
UPDATE Facture SET status = 'paye', date_paiement = '2024-03-30' WHERE facture_id = '296_368';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-03', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 368;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (368, '296_368', '2024-04-04', '25925');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (369, 120, 1, 5, '2023-11-05', '324420230369');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-29', date_etude = '2023-12-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 369;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (370, 33, 1, 4, '2023-04-08', '324320230370');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-17' WHERE affaire_id = 370;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('33_370', 370, '2023-07-27', '2023-08-27', '2554', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 370;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-31' WHERE facture_id = '33_370';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-01', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 370;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (370, '33_370', '2023-08-04', '2554');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (371, 136, 1, 2, '2022-06-23', '324120220371');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-24' WHERE affaire_id = 371;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('136_371', 371, '2022-07-03', '2022-08-03', '9467', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-11', motif_annulation = 'non paiement coté client' WHERE affaire_id = 371;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (371, 371, NULL, 'non reussi', '2022-07-11');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (372, 124, 1, 4, '2023-10-16', '324320230372');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-20', date_etude = '2023-10-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 372;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (373, 45, 1, 5, '2023-01-17', '324420230373');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-14', date_etude = '2023-03-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 373;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (374, 16, 1, 1, '2023-09-02', '324020230374');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-17' WHERE affaire_id = 374;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('16_374', 374, '2023-09-23', '2023-10-23', '142', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-27', motif_annulation = 'non paiement coté client' WHERE affaire_id = 374;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (374, 374, NULL, 'non reussi', '2023-09-27');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (375, 89, 1, 1, '2023-07-19', '324020230375');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-24', date_etude = '2023-07-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 375;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (376, 209, 1, 3, '2022-05-19', '324220220376');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-03' WHERE affaire_id = 376;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('209_376', 376, '2022-06-07', '2022-07-07', '18615', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-17', motif_annulation = 'non paiement coté client' WHERE affaire_id = 376;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (376, 376, NULL, 'non reussi', '2022-06-17');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (377, 88, 1, 4, '2023-06-23', '324320230377');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-20', date_etude = '2023-07-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 377;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (378, 191, 1, 4, '2023-11-21', '324320230378');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-12' WHERE affaire_id = 378;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('191_378', 378, '2024-01-13', '2024-02-13', '11851', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 378;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (378, 378, NULL, 'non reussi', '2024-01-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (379, 266, 1, 4, '2022-07-23', '324320220379');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-11' WHERE affaire_id = 379;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('266_379', 379, '2022-10-14', '2022-11-14', '23770', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 379;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-17' WHERE facture_id = '266_379';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-10-22' WHERE affaire_id = 379;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-10-23' WHERE affaire_id = 379;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 379;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (380, 48, 1, 1, '2023-09-22', '324020230380');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-24' WHERE affaire_id = 380;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('48_380', 380, '2023-10-04', '2023-11-04', '21158', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-14', motif_annulation = 'non paiement coté client' WHERE affaire_id = 380;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (380, 380, NULL, 'non reussi', '2023-10-14');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (381, 85, 1, 4, '2022-11-05', '324320220381');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-09', date_etude = '2022-11-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 381;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (382, 81, 1, 4, '2023-04-28', '324320230382');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-21', date_etude = '2023-06-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 382;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (383, 26, 1, 4, '2023-10-31', '324320230383');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-10', date_etude = '2023-11-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 383;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (384, 162, 1, 4, '2022-10-09', '324320220384');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-04' WHERE affaire_id = 384;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('162_384', 384, '2023-01-09', '2023-02-09', '31991', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 384;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-18' WHERE facture_id = '162_384';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-01-22' WHERE affaire_id = 384;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-23', motif_annulation = 'réalisation ratée' WHERE affaire_id = 384;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (385, 157, 1, 5, '2022-04-30', '324420220385');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-03' WHERE affaire_id = 385;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('157_385', 385, '2022-08-07', '2022-09-07', '28713', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-13', motif_annulation = 'non paiement coté client' WHERE affaire_id = 385;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (385, 385, NULL, 'non reussi', '2022-08-13');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (386, 236, 1, 4, '2022-09-16', '324320220386');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-28', date_etude = '2022-10-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 386;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (387, 51, 1, 5, '2023-06-19', '324420230387');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-31' WHERE affaire_id = 387;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('51_387', 387, '2023-09-09', '2023-10-09', '27751', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 387;
UPDATE Facture SET status = 'paye', date_paiement = '2023-09-19' WHERE facture_id = '51_387';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-22', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 387;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (387, '51_387', '2023-09-26', '27751');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (388, 262, 1, 3, '2023-04-24', '324220230388');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-13', date_etude = '2023-05-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 388;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (389, 283, 1, 4, '2023-02-10', '324320230389');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-08' WHERE affaire_id = 389;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('283_389', 389, '2023-04-12', '2023-05-12', '4296', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-14', motif_annulation = 'non paiement coté client' WHERE affaire_id = 389;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (389, 389, NULL, 'non reussi', '2023-04-14');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (390, 273, 1, 3, '2022-10-16', '324220220390');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-21' WHERE affaire_id = 390;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('273_390', 390, '2022-10-23', '2022-11-23', '942', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 390;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-31' WHERE facture_id = '273_390';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-04', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 390;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (390, '273_390', '2022-11-07', '942');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (391, 5, 1, 3, '2022-11-22', '324220220391');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-15', date_etude = '2022-12-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 391;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (392, 136, 1, 5, '2023-07-08', '324420230392');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-03', date_etude = '2023-08-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 392;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (393, 170, 1, 3, '2023-09-12', '324220230393');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-08' WHERE affaire_id = 393;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('170_393', 393, '2023-12-15', '2024-01-15', '25098', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 393;
UPDATE Facture SET status = 'paye', date_paiement = '2023-12-19' WHERE facture_id = '170_393';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-12-23' WHERE affaire_id = 393;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-24', motif_annulation = 'réalisation ratée' WHERE affaire_id = 393;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (394, 23, 1, 4, '2023-04-14', '324320230394');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-11' WHERE affaire_id = 394;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('23_394', 394, '2023-06-12', '2023-07-12', '16734', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 394;
UPDATE Facture SET status = 'paye', date_paiement = '2023-06-16' WHERE facture_id = '23_394';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-20', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 394;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (394, '23_394', '2023-06-23', '16734');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (395, 198, 1, 2, '2022-08-30', '324120220395');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-23', date_etude = '2022-10-03',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 395;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (396, 116, 1, 4, '2022-12-25', '324320220396');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-19', date_etude = '2023-02-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 396;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (397, 60, 1, 5, '2022-06-14', '324420220397');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-27' WHERE affaire_id = 397;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('60_397', 397, '2022-09-05', '2022-10-05', '23768', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 397;
UPDATE Facture SET status = 'paye', date_paiement = '2022-09-13' WHERE facture_id = '60_397';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-09-16' WHERE affaire_id = 397;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-09-18' WHERE affaire_id = 397;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 397;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (398, 138, 1, 5, '2023-06-09', '324420230398');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-15', date_etude = '2023-07-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 398;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (399, 166, 1, 2, '2023-07-18', '324120230399');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-06', date_etude = '2023-09-03',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 399;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (400, 45, 1, 2, '2023-05-22', '324120230400');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-09', date_etude = '2023-06-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 400;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (401, 141, 1, 4, '2022-03-30', '324320220401');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-01', date_etude = '2022-05-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 401;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (402, 10, 1, 4, '2022-12-20', '324320220402');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-30', date_etude = '2023-02-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 402;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (403, 130, 1, 2, '2022-02-28', '324120220403');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-13' WHERE affaire_id = 403;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('130_403', 403, '2022-03-15', '2022-04-15', '19868', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 403;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (403, 403, NULL, 'non reussi', '2022-03-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (404, 253, 1, 2, '2022-09-10', '324120220404');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-31', date_etude = '2022-10-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 404;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (405, 287, 1, 1, '2022-04-11', '324020220405');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-28', date_etude = '2022-05-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 405;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (406, 93, 1, 4, '2022-04-09', '324320220406');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-16' WHERE affaire_id = 406;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('93_406', 406, '2022-06-17', '2022-07-17', '11356', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-26', motif_annulation = 'non paiement coté client' WHERE affaire_id = 406;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (406, 406, NULL, 'non reussi', '2022-06-26');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (407, 152, 1, 5, '2023-05-09', '324420230407');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-29', date_etude = '2023-05-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 407;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (408, 220, 1, 1, '2022-07-19', '324020220408');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-19', date_etude = '2022-08-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 408;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (409, 262, 1, 3, '2023-05-11', '324220230409');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-20', date_etude = '2023-05-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 409;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (410, 232, 1, 2, '2022-08-26', '324120220410');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-02' WHERE affaire_id = 410;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('232_410', 410, '2022-10-12', '2022-11-12', '26870', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-14', motif_annulation = 'non paiement coté client' WHERE affaire_id = 410;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (410, 410, NULL, 'non reussi', '2022-10-14');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (411, 118, 1, 1, '2023-06-14', '324020230411');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-29', date_etude = '2023-06-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 411;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (412, 228, 1, 1, '2022-12-08', '324020220412');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-13' WHERE affaire_id = 412;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('228_412', 412, '2023-02-23', '2023-03-23', '8134', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 412;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-03' WHERE facture_id = '228_412';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-06', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 412;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (412, '228_412', '2023-03-07', '8134');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (413, 120, 1, 2, '2022-08-02', '324120220413');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-09', date_etude = '2022-09-14',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 413;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (414, 51, 1, 5, '2022-07-16', '324420220414');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-07' WHERE affaire_id = 414;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('51_414', 414, '2022-08-16', '2022-09-16', '3389', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 414;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-26' WHERE facture_id = '51_414';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-08-29' WHERE affaire_id = 414;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-09-02' WHERE affaire_id = 414;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 414;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (415, 38, 1, 2, '2022-09-14', '324120220415');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-03', date_etude = '2022-11-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 415;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (416, 278, 1, 5, '2023-05-20', '324420230416');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-11', date_etude = '2023-05-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 416;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (417, 128, 1, 4, '2022-09-23', '324320220417');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-25' WHERE affaire_id = 417;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('128_417', 417, '2022-12-27', '2023-01-27', '21596', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-04', motif_annulation = 'non paiement coté client' WHERE affaire_id = 417;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (417, 417, NULL, 'non reussi', '2023-01-04');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (418, 137, 1, 2, '2022-11-01', '324120220418');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-18' WHERE affaire_id = 418;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('137_418', 418, '2022-11-21', '2022-12-21', '31825', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 418;
UPDATE Facture SET status = 'paye', date_paiement = '2022-11-24' WHERE facture_id = '137_418';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-25', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 418;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (418, '137_418', '2022-11-29', '31825');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (419, 149, 1, 2, '2022-09-15', '324120220419');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-09' WHERE affaire_id = 419;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('149_419', 419, '2022-10-17', '2022-11-17', '30393', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-21', motif_annulation = 'non paiement coté client' WHERE affaire_id = 419;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (419, 419, NULL, 'non reussi', '2022-10-21');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (420, 290, 1, 5, '2022-01-23', '324420220420');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-04', date_etude = '2022-03-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 420;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (421, 11, 1, 4, '2023-11-26', '324320230421');
UPDATE Affaire SET status_id = 2, date_etude = '2024-02-15' WHERE affaire_id = 421;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('11_421', 421, '2024-02-22', '2024-03-22', '8266', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 421;
UPDATE Facture SET status = 'paye', date_paiement = '2024-02-29' WHERE facture_id = '11_421';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-05', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 421;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (421, '11_421', '2024-03-07', '8266');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (422, 88, 1, 3, '2022-04-05', '324220220422');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-03', date_etude = '2022-05-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 422;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (423, 94, 1, 2, '2023-10-27', '324120230423');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-19' WHERE affaire_id = 423;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('94_423', 423, '2023-11-20', '2023-12-20', '10222', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 423;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (423, 423, NULL, 'non reussi', '2023-11-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (424, 224, 1, 5, '2023-12-25', '324420230424');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-30' WHERE affaire_id = 424;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('224_424', 424, '2024-01-02', '2024-02-02', '4093', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 424;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-06' WHERE facture_id = '224_424';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-10', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 424;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (424, '224_424', '2024-01-14', '4093');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (425, 160, 1, 2, '2023-02-09', '324120230425');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-15' WHERE affaire_id = 425;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('160_425', 425, '2023-03-17', '2023-04-17', '19571', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 425;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-23' WHERE facture_id = '160_425';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-03-24' WHERE affaire_id = 425;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-25', motif_annulation = 'réalisation ratée' WHERE affaire_id = 425;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (426, 86, 1, 2, '2023-05-17', '324120230426');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-24', date_etude = '2023-06-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 426;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (427, 132, 1, 2, '2022-01-29', '324120220427');
UPDATE Affaire SET status_id = 2, date_etude = '2022-02-06' WHERE affaire_id = 427;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('132_427', 427, '2022-02-11', '2022-03-11', '16109', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-02-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 427;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (427, 427, NULL, 'non reussi', '2022-02-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (428, 31, 1, 5, '2022-10-07', '324420220428');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-20' WHERE affaire_id = 428;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('31_428', 428, '2022-10-25', '2022-11-25', '20117', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 428;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-29' WHERE facture_id = '31_428';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-10-30' WHERE affaire_id = 428;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-11-01' WHERE affaire_id = 428;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 428;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (429, 47, 1, 5, '2023-11-27', '324420230429');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-15', date_etude = '2023-12-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 429;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (430, 39, 1, 4, '2022-01-18', '324320220430');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-09', date_etude = '2022-02-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 430;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (431, 66, 1, 4, '2023-06-13', '324320230431');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-16' WHERE affaire_id = 431;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('66_431', 431, '2023-06-17', '2023-07-17', '30055', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-18', motif_annulation = 'non paiement coté client' WHERE affaire_id = 431;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (431, 431, NULL, 'non reussi', '2023-06-18');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (432, 3, 1, 2, '2023-03-03', '324120230432');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-05', date_etude = '2023-03-05',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 432;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (433, 72, 1, 2, '2022-02-07', '324120220433');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-03', date_etude = '2022-02-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 433;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (434, 297, 1, 2, '2023-10-11', '324120230434');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-23', date_etude = '2023-10-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 434;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (435, 114, 1, 3, '2023-04-23', '324220230435');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-13', date_etude = '2023-05-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 435;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (436, 238, 1, 1, '2023-07-08', '324020230436');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-04', date_etude = '2023-08-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 436;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (437, 36, 1, 4, '2023-07-18', '324320230437');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-20', date_etude = '2023-08-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 437;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (438, 68, 1, 2, '2022-06-30', '324120220438');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-11' WHERE affaire_id = 438;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('68_438', 438, '2022-09-13', '2022-10-13', '15771', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 438;
UPDATE Facture SET status = 'paye', date_paiement = '2022-09-18' WHERE facture_id = '68_438';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-09-20' WHERE affaire_id = 438;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-23', motif_annulation = 'réalisation ratée' WHERE affaire_id = 438;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (439, 216, 1, 2, '2023-06-02', '324120230439');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-21', date_etude = '2023-07-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 439;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (440, 93, 1, 4, '2022-06-30', '324320220440');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-17', date_etude = '2022-07-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 440;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (441, 14, 1, 4, '2022-06-07', '324320220441');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-17', date_etude = '2022-07-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 441;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (442, 173, 1, 1, '2023-06-16', '324020230442');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-04' WHERE affaire_id = 442;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('173_442', 442, '2023-07-08', '2023-08-08', '23563', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-12', motif_annulation = 'non paiement coté client' WHERE affaire_id = 442;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (442, 442, NULL, 'non reussi', '2023-07-12');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (443, 218, 1, 3, '2022-06-25', '324220220443');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-01', date_etude = '2022-08-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 443;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (444, 125, 1, 3, '2023-04-08', '324220230444');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-17', date_etude = '2023-04-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 444;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (445, 227, 1, 2, '2023-09-14', '324120230445');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-29' WHERE affaire_id = 445;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('227_445', 445, '2023-10-04', '2023-11-04', '32219', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 445;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-07' WHERE facture_id = '227_445';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-10-12' WHERE affaire_id = 445;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-17', motif_annulation = 'réalisation ratée' WHERE affaire_id = 445;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (446, 91, 1, 4, '2023-01-23', '324320230446');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-03' WHERE affaire_id = 446;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('91_446', 446, '2023-02-04', '2023-03-04', '28213', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 446;
UPDATE Facture SET status = 'paye', date_paiement = '2023-02-05' WHERE facture_id = '91_446';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-02-10' WHERE affaire_id = 446;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-11', motif_annulation = 'réalisation ratée' WHERE affaire_id = 446;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (447, 7, 1, 1, '2023-01-15', '324020230447');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-07' WHERE affaire_id = 447;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('7_447', 447, '2023-02-10', '2023-03-10', '12840', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-12', motif_annulation = 'non paiement coté client' WHERE affaire_id = 447;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (447, 447, NULL, 'non reussi', '2023-02-12');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (448, 269, 1, 2, '2022-06-30', '324120220448');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-06', date_etude = '2022-07-05',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 448;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (449, 264, 1, 3, '2023-06-24', '324220230449');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-16', date_etude = '2023-07-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 449;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (450, 146, 1, 1, '2023-01-01', '324020230450');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-21', date_etude = '2023-01-14',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 450;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (451, 46, 1, 2, '2023-08-29', '324120230451');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-11', date_etude = '2023-10-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 451;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (452, 267, 1, 4, '2022-07-17', '324320220452');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-26' WHERE affaire_id = 452;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('267_452', 452, '2022-10-02', '2022-11-02', '9166', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 452;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-12' WHERE facture_id = '267_452';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-14', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 452;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (452, '267_452', '2022-10-15', '9166');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (453, 136, 1, 4, '2023-06-23', '324320230453');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-24' WHERE affaire_id = 453;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('136_453', 453, '2023-06-28', '2023-07-28', '21949', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-30', motif_annulation = 'non paiement coté client' WHERE affaire_id = 453;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (453, 453, NULL, 'non reussi', '2023-06-30');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (454, 163, 1, 5, '2022-01-15', '324420220454');
UPDATE Affaire SET status_id = 2, date_etude = '2022-02-22' WHERE affaire_id = 454;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('163_454', 454, '2022-02-26', '2022-03-26', '3349', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-03', motif_annulation = 'non paiement coté client' WHERE affaire_id = 454;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (454, 454, NULL, 'non reussi', '2022-03-03');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (455, 195, 1, 5, '2022-08-06', '324420220455');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-08', date_etude = '2022-08-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 455;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (456, 35, 1, 1, '2022-10-04', '324020220456');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-12', date_etude = '2022-11-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 456;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (457, 224, 1, 1, '2023-09-13', '324020230457');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-06', date_etude = '2023-10-03',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 457;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (458, 96, 1, 4, '2023-10-10', '324320230458');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-15' WHERE affaire_id = 458;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('96_458', 458, '2023-11-20', '2023-12-20', '20382', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 458;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-28' WHERE facture_id = '96_458';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-12-03' WHERE affaire_id = 458;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-12-06' WHERE affaire_id = 458;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 458;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (459, 150, 1, 2, '2023-01-14', '324120230459');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-24' WHERE affaire_id = 459;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('150_459', 459, '2023-02-28', '2023-03-28', '15038', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 459;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-09' WHERE facture_id = '150_459';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-03-13' WHERE affaire_id = 459;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-14', motif_annulation = 'réalisation ratée' WHERE affaire_id = 459;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (460, 159, 1, 1, '2022-02-06', '324020220460');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-03' WHERE affaire_id = 460;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('159_460', 460, '2022-05-13', '2022-06-13', '4158', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 460;
UPDATE Facture SET status = 'paye', date_paiement = '2022-05-14' WHERE facture_id = '159_460';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-05-16' WHERE affaire_id = 460;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-17', motif_annulation = 'réalisation ratée' WHERE affaire_id = 460;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (461, 176, 1, 3, '2023-04-24', '324220230461');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-15' WHERE affaire_id = 461;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('176_461', 461, '2023-07-18', '2023-08-18', '20967', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 461;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-21' WHERE facture_id = '176_461';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-07-25' WHERE affaire_id = 461;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-07-30' WHERE affaire_id = 461;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 461;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (462, 169, 1, 1, '2022-05-11', '324020220462');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-11', date_etude = '2022-05-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 462;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (463, 57, 1, 5, '2023-12-04', '324420230463');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-09', date_etude = '2024-01-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 463;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (464, 295, 1, 5, '2023-08-16', '324420230464');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-13' WHERE affaire_id = 464;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('295_464', 464, '2023-11-23', '2023-12-23', '15142', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 464;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-28' WHERE facture_id = '295_464';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-02', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 464;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (464, '295_464', '2023-12-03', '15142');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (465, 250, 1, 5, '2023-12-16', '324420230465');
UPDATE Affaire SET status_id = 2, date_etude = '2024-02-11' WHERE affaire_id = 465;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('250_465', 465, '2024-02-14', '2024-03-14', '20943', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 465;
UPDATE Facture SET status = 'paye', date_paiement = '2024-02-23' WHERE facture_id = '250_465';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-24', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 465;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (465, '250_465', '2024-02-28', '20943');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (466, 145, 1, 3, '2023-09-20', '324220230466');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-03' WHERE affaire_id = 466;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('145_466', 466, '2023-10-13', '2023-11-13', '17587', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-15', motif_annulation = 'non paiement coté client' WHERE affaire_id = 466;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (466, 466, NULL, 'non reussi', '2023-10-15');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (467, 108, 1, 4, '2022-12-16', '324320220467');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-13' WHERE affaire_id = 467;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('108_467', 467, '2023-02-19', '2023-03-19', '21729', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-28', motif_annulation = 'non paiement coté client' WHERE affaire_id = 467;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (467, 467, NULL, 'non reussi', '2023-02-28');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (468, 204, 1, 1, '2022-05-01', '324020220468');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-11', date_etude = '2022-05-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 468;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (469, 11, 1, 2, '2023-05-23', '324120230469');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-18' WHERE affaire_id = 469;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('11_469', 469, '2023-08-19', '2023-09-19', '7887', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 469;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (469, 469, NULL, 'non reussi', '2023-08-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (470, 50, 1, 5, '2022-11-27', '324420220470');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-25', date_etude = '2023-01-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 470;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (471, 55, 1, 2, '2022-11-24', '324120220471');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-28' WHERE affaire_id = 471;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('55_471', 471, '2023-02-06', '2023-03-06', '17846', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 471;
UPDATE Facture SET status = 'paye', date_paiement = '2023-02-09' WHERE facture_id = '55_471';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-11', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 471;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (471, '55_471', '2023-02-14', '17846');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (472, 242, 1, 2, '2023-06-09', '324120230472');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-02' WHERE affaire_id = 472;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('242_472', 472, '2023-08-10', '2023-09-10', '20528', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 472;
UPDATE Facture SET status = 'paye', date_paiement = '2023-08-12' WHERE facture_id = '242_472';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-16', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 472;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (472, '242_472', '2023-08-21', '20528');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (473, 90, 1, 4, '2022-09-05', '324320220473');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-30', date_etude = '2022-10-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 473;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (474, 152, 1, 1, '2022-10-09', '324020220474');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-21', date_etude = '2022-12-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 474;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (475, 173, 1, 3, '2023-08-24', '324220230475');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-29' WHERE affaire_id = 475;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('173_475', 475, '2023-11-01', '2023-12-01', '4926', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 475;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-04' WHERE facture_id = '173_475';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-06', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 475;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (475, '173_475', '2023-11-08', '4926');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (476, 84, 1, 2, '2022-01-08', '324120220476');
UPDATE Affaire SET status_id = 2, date_etude = '2022-01-18' WHERE affaire_id = 476;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('84_476', 476, '2022-01-27', '2022-02-27', '12044', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-01-28', motif_annulation = 'non paiement coté client' WHERE affaire_id = 476;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (476, 476, NULL, 'non reussi', '2022-01-28');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (477, 135, 1, 5, '2022-08-07', '324420220477');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-13', date_etude = '2022-09-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 477;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (478, 218, 1, 4, '2023-08-07', '324320230478');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-31', date_etude = '2023-08-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 478;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (479, 268, 1, 3, '2023-10-19', '324220230479');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-18', date_etude = '2023-11-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 479;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (480, 246, 1, 5, '2023-12-04', '324420230480');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-19' WHERE affaire_id = 480;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('246_480', 480, '2024-01-24', '2024-02-24', '11550', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 480;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-27' WHERE facture_id = '246_480';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-31', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 480;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (480, '246_480', '2024-02-04', '11550');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (481, 288, 1, 3, '2023-12-31', '324220230481');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-01', date_etude = '2024-01-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 481;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (482, 39, 1, 5, '2022-08-14', '324420220482');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-10', date_etude = '2022-08-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 482;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (483, 193, 1, 3, '2022-06-01', '324220220483');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-03', date_etude = '2022-06-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 483;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (484, 295, 1, 5, '2022-01-20', '324420220484');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-18' WHERE affaire_id = 484;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('295_484', 484, '2022-04-22', '2022-05-22', '32583', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 484;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-27' WHERE facture_id = '295_484';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-29', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 484;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (484, '295_484', '2022-05-02', '32583');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (485, 12, 1, 2, '2023-06-11', '324120230485');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-16', date_etude = '2023-07-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 485;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (486, 190, 1, 4, '2022-10-25', '324320220486');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-26' WHERE affaire_id = 486;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('190_486', 486, '2022-12-03', '2023-01-03', '26015', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-11', motif_annulation = 'non paiement coté client' WHERE affaire_id = 486;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (486, 486, NULL, 'non reussi', '2022-12-11');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (487, 270, 1, 3, '2023-03-12', '324220230487');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-30' WHERE affaire_id = 487;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('270_487', 487, '2023-05-06', '2023-06-06', '12561', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-12', motif_annulation = 'non paiement coté client' WHERE affaire_id = 487;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (487, 487, NULL, 'non reussi', '2023-05-12');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (488, 59, 1, 3, '2023-03-23', '324220230488');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-11', date_etude = '2023-05-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 488;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (489, 151, 1, 2, '2023-11-21', '324120230489');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-18', date_etude = '2023-12-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 489;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (490, 198, 1, 1, '2022-02-19', '324020220490');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-03' WHERE affaire_id = 490;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('198_490', 490, '2022-03-04', '2022-04-04', '18316', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 490;
UPDATE Facture SET status = 'paye', date_paiement = '2022-03-12' WHERE facture_id = '198_490';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-16', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 490;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (490, '198_490', '2022-03-20', '18316');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (491, 72, 1, 2, '2022-04-06', '324120220491');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-30', date_etude = '2022-05-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 491;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (492, 288, 1, 1, '2022-07-12', '324020220492');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-30', date_etude = '2022-07-13',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 492;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (493, 164, 1, 2, '2022-04-26', '324120220493');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-16', date_etude = '2022-05-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 493;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (494, 195, 1, 5, '2022-09-14', '324420220494');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-12' WHERE affaire_id = 494;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('195_494', 494, '2022-12-16', '2023-01-16', '27148', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 494;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (494, 494, NULL, 'non reussi', '2022-12-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (495, 160, 1, 1, '2022-07-01', '324020220495');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-07', date_etude = '2022-08-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 495;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (496, 294, 1, 5, '2023-11-16', '324420230496');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-27' WHERE affaire_id = 496;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('294_496', 496, '2024-01-30', '2024-03-01', '27100', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-02', motif_annulation = 'non paiement coté client' WHERE affaire_id = 496;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (496, 496, NULL, 'non reussi', '2024-02-02');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (497, 112, 1, 4, '2022-04-07', '324320220497');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-11', date_etude = '2022-05-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 497;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (498, 186, 1, 5, '2022-11-06', '324420220498');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-01' WHERE affaire_id = 498;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('186_498', 498, '2023-02-11', '2023-03-11', '11317', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 498;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (498, 498, NULL, 'non reussi', '2023-02-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (499, 257, 1, 2, '2022-11-04', '324120220499');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-02', date_etude = '2022-11-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 499;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (500, 271, 1, 3, '2023-11-12', '324220230500');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-06-12', date_etude = '2023-12-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 500;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (501, 288, 1, 4, '2023-07-27', '324320230501');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-01', date_etude = '2023-09-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 501;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (502, 20, 1, 4, '2023-04-18', '324320230502');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-29' WHERE affaire_id = 502;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('20_502', 502, '2023-07-03', '2023-08-03', '3622', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 502;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-12' WHERE facture_id = '20_502';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-07-15' WHERE affaire_id = 502;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-07-17' WHERE affaire_id = 502;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 502;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (503, 43, 1, 4, '2023-09-17', '324320230503');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-06', date_etude = '2023-09-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 503;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (504, 70, 1, 2, '2022-02-21', '324120220504');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-14', date_etude = '2022-04-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 504;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (505, 8, 1, 4, '2023-08-18', '324320230505');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-03', date_etude = '2023-08-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 505;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (506, 66, 1, 4, '2022-04-23', '324320220506');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-20' WHERE affaire_id = 506;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('66_506', 506, '2022-07-26', '2022-08-26', '23086', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 506;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-03' WHERE facture_id = '66_506';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-04', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 506;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (506, '66_506', '2022-08-09', '23086');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (507, 106, 1, 3, '2023-08-27', '324220230507');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-23' WHERE affaire_id = 507;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('106_507', 507, '2023-10-31', '2023-12-01', '731', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 507;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-07' WHERE facture_id = '106_507';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-11-09' WHERE affaire_id = 507;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-11-11' WHERE affaire_id = 507;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 507;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (508, 32, 1, 3, '2023-12-23', '324220230508');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-18', date_etude = '2024-02-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 508;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (509, 31, 1, 1, '2022-02-24', '324020220509');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-18', date_etude = '2022-04-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 509;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (510, 290, 1, 3, '2022-12-03', '324220220510');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-03', date_etude = '2022-12-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 510;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (511, 185, 1, 1, '2022-12-28', '324020220511');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-10' WHERE affaire_id = 511;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('185_511', 511, '2023-02-20', '2023-03-20', '24394', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 511;
UPDATE Facture SET status = 'paye', date_paiement = '2023-02-25' WHERE facture_id = '185_511';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-26', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 511;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (511, '185_511', '2023-02-27', '24394');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (512, 254, 1, 5, '2022-05-24', '324420220512');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-20', date_etude = '2022-06-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 512;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (513, 247, 1, 3, '2023-11-08', '324220230513');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-02' WHERE affaire_id = 513;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('247_513', 513, '2023-12-12', '2024-01-12', '14201', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 513;
UPDATE Facture SET status = 'paye', date_paiement = '2023-12-13' WHERE facture_id = '247_513';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-12-14' WHERE affaire_id = 513;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-12-17' WHERE affaire_id = 513;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 513;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (514, 279, 1, 4, '2023-12-14', '324320230514');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-08-02', date_etude = '2024-02-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 514;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (515, 79, 1, 1, '2022-10-31', '324020220515');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-08' WHERE affaire_id = 515;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('79_515', 515, '2023-02-10', '2023-03-10', '6891', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 515;
UPDATE Facture SET status = 'paye', date_paiement = '2023-02-18' WHERE facture_id = '79_515';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-02-20' WHERE affaire_id = 515;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-21', motif_annulation = 'réalisation ratée' WHERE affaire_id = 515;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (516, 71, 1, 5, '2023-10-28', '324420230516');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-16' WHERE affaire_id = 516;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('71_516', 516, '2024-01-25', '2024-02-25', '11203', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-30', motif_annulation = 'non paiement coté client' WHERE affaire_id = 516;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (516, 516, NULL, 'non reussi', '2024-01-30');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (517, 170, 1, 5, '2022-04-29', '324420220517');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-05' WHERE affaire_id = 517;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('170_517', 517, '2022-08-12', '2022-09-12', '10307', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 517;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-15' WHERE facture_id = '170_517';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-08-20' WHERE affaire_id = 517;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-08-24' WHERE affaire_id = 517;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 517;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (518, 227, 1, 4, '2022-03-18', '324320220518');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-26', date_etude = '2022-04-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 518;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (519, 78, 1, 5, '2022-01-09', '324420220519');
UPDATE Affaire SET status_id = 2, date_etude = '2022-01-25' WHERE affaire_id = 519;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('78_519', 519, '2022-01-27', '2022-02-27', '27329', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 519;
UPDATE Facture SET status = 'paye', date_paiement = '2022-02-03' WHERE facture_id = '78_519';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-02-06', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 519;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (519, '78_519', '2022-02-11', '27329');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (520, 218, 1, 2, '2023-06-06', '324120230520');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-29', date_etude = '2023-07-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 520;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (521, 141, 1, 5, '2022-06-23', '324420220521');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-23', date_etude = '2022-07-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 521;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (522, 193, 1, 3, '2023-10-04', '324220230522');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-13', date_etude = '2023-10-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 522;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (523, 55, 1, 4, '2022-06-10', '324320220523');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-24', date_etude = '2022-06-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 523;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (524, 50, 1, 3, '2023-06-30', '324220230524');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-02', date_etude = '2023-08-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 524;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (525, 189, 1, 3, '2022-05-25', '324220220525');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-06', date_etude = '2022-06-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 525;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (526, 146, 1, 5, '2023-02-10', '324420230526');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-25' WHERE affaire_id = 526;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('146_526', 526, '2023-03-03', '2023-04-03', '12107', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 526;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-07' WHERE facture_id = '146_526';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-08', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 526;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (526, '146_526', '2023-03-13', '12107');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (527, 111, 1, 5, '2022-12-01', '324420220527');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-07', date_etude = '2023-01-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 527;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (528, 6, 1, 3, '2022-11-25', '324220220528');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-08' WHERE affaire_id = 528;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('6_528', 528, '2023-02-09', '2023-03-09', '7471', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 528;
UPDATE Facture SET status = 'paye', date_paiement = '2023-02-11' WHERE facture_id = '6_528';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-14', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 528;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (528, '6_528', '2023-02-18', '7471');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (529, 176, 1, 1, '2022-04-10', '324020220529');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-04', date_etude = '2022-04-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 529;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (530, 117, 1, 1, '2022-03-22', '324020220530');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-16', date_etude = '2022-04-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 530;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (531, 230, 1, 1, '2022-02-27', '324020220531');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-06' WHERE affaire_id = 531;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('230_531', 531, '2022-03-13', '2022-04-13', '19076', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 531;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (531, 531, NULL, 'non reussi', '2022-03-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (532, 106, 1, 1, '2023-05-22', '324020230532');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-01' WHERE affaire_id = 532;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('106_532', 532, '2023-06-07', '2023-07-07', '13404', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-09', motif_annulation = 'non paiement coté client' WHERE affaire_id = 532;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (532, 532, NULL, 'non reussi', '2023-06-09');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (533, 228, 1, 4, '2023-04-01', '324320230533');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-21', date_etude = '2023-05-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 533;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (534, 148, 1, 1, '2022-06-06', '324020220534');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-22' WHERE affaire_id = 534;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('148_534', 534, '2022-09-01', '2022-10-01', '13995', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-06', motif_annulation = 'non paiement coté client' WHERE affaire_id = 534;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (534, 534, NULL, 'non reussi', '2022-09-06');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (535, 219, 1, 1, '2022-09-11', '324020220535');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-14' WHERE affaire_id = 535;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('219_535', 535, '2022-12-22', '2023-01-22', '5867', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-31', motif_annulation = 'non paiement coté client' WHERE affaire_id = 535;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (535, 535, NULL, 'non reussi', '2022-12-31');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (536, 263, 1, 4, '2022-05-13', '324320220536');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-15', date_etude = '2022-06-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 536;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (537, 148, 1, 2, '2023-10-07', '324120230537');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-03' WHERE affaire_id = 537;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('148_537', 537, '2023-12-12', '2024-01-12', '22729', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 537;
UPDATE Facture SET status = 'paye', date_paiement = '2023-12-18' WHERE facture_id = '148_537';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-22', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 537;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (537, '148_537', '2023-12-23', '22729');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (538, 48, 1, 3, '2022-06-17', '324220220538');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-10' WHERE affaire_id = 538;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('48_538', 538, '2022-08-13', '2022-09-13', '21200', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 538;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-20' WHERE facture_id = '48_538';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-22', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 538;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (538, '48_538', '2022-08-23', '21200');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (539, 209, 1, 2, '2022-03-21', '324120220539');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-29' WHERE affaire_id = 539;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('209_539', 539, '2022-04-04', '2022-05-04', '21716', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 539;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-09' WHERE facture_id = '209_539';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-04-12' WHERE affaire_id = 539;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-14', motif_annulation = 'réalisation ratée' WHERE affaire_id = 539;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (540, 232, 1, 4, '2022-10-30', '324320220540');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-09', date_etude = '2022-11-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 540;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (541, 185, 1, 5, '2023-08-08', '324420230541');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-18', date_etude = '2023-08-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 541;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (542, 156, 1, 4, '2022-11-05', '324320220542');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-10', date_etude = '2022-12-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 542;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (543, 131, 1, 3, '2022-11-02', '324220220543');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-23' WHERE affaire_id = 543;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('131_543', 543, '2022-12-27', '2023-01-27', '643', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-05', motif_annulation = 'non paiement coté client' WHERE affaire_id = 543;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (543, 543, NULL, 'non reussi', '2023-01-05');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (544, 48, 1, 3, '2022-12-21', '324220220544');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-12' WHERE affaire_id = 544;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('48_544', 544, '2023-02-20', '2023-03-20', '10660', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-28', motif_annulation = 'non paiement coté client' WHERE affaire_id = 544;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (544, 544, NULL, 'non reussi', '2023-02-28');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (545, 94, 1, 4, '2023-04-09', '324320230545');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-05', date_etude = '2023-05-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 545;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (546, 229, 1, 2, '2022-07-11', '324120220546');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-12' WHERE affaire_id = 546;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('229_546', 546, '2022-10-18', '2022-11-18', '31245', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 546;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-21' WHERE facture_id = '229_546';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-26', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 546;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (546, '229_546', '2022-10-27', '31245');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (547, 175, 1, 4, '2023-04-11', '324320230547');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-11', date_etude = '2023-05-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 547;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (548, 169, 1, 4, '2023-11-22', '324320230548');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-23', date_etude = '2023-12-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 548;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (549, 153, 1, 4, '2023-02-26', '324320230549');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-21' WHERE affaire_id = 549;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('153_549', 549, '2023-05-24', '2023-06-24', '7627', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 549;
UPDATE Facture SET status = 'paye', date_paiement = '2023-05-27' WHERE facture_id = '153_549';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-05-28' WHERE affaire_id = 549;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-05-29' WHERE affaire_id = 549;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 549;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (550, 109, 1, 2, '2023-11-07', '324120230550');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-19', date_etude = '2024-01-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 550;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (551, 214, 1, 3, '2022-03-02', '324220220551');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-06', date_etude = '2022-04-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 551;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (552, 28, 1, 4, '2022-07-11', '324320220552');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-06' WHERE affaire_id = 552;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('28_552', 552, '2022-08-10', '2022-09-10', '28821', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 552;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-18' WHERE facture_id = '28_552';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-08-19' WHERE affaire_id = 552;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-08-23' WHERE affaire_id = 552;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 552;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (553, 72, 1, 4, '2023-09-11', '324320230553');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-16', date_etude = '2023-10-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 553;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (554, 191, 1, 4, '2023-04-18', '324320230554');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-29' WHERE affaire_id = 554;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('191_554', 554, '2023-07-04', '2023-08-04', '21332', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 554;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-10' WHERE facture_id = '191_554';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-07-11' WHERE affaire_id = 554;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-07-12' WHERE affaire_id = 554;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 554;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (555, 280, 1, 4, '2022-06-14', '324320220555');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-08', date_etude = '2022-07-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 555;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (556, 96, 1, 5, '2022-04-18', '324420220556');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-06' WHERE affaire_id = 556;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('96_556', 556, '2022-07-10', '2022-08-10', '28954', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 556;
UPDATE Facture SET status = 'paye', date_paiement = '2022-07-19' WHERE facture_id = '96_556';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-20', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 556;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (556, '96_556', '2022-07-22', '28954');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (557, 221, 1, 3, '2023-04-05', '324220230557');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-05' WHERE affaire_id = 557;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('221_557', 557, '2023-06-07', '2023-07-07', '20303', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 557;
UPDATE Facture SET status = 'paye', date_paiement = '2023-06-12' WHERE facture_id = '221_557';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-06-17' WHERE affaire_id = 557;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-20', motif_annulation = 'réalisation ratée' WHERE affaire_id = 557;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (558, 64, 1, 5, '2023-06-29', '324420230558');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-18', date_etude = '2023-07-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 558;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (559, 104, 1, 2, '2022-02-01', '324120220559');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-09' WHERE affaire_id = 559;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('104_559', 559, '2022-04-11', '2022-05-11', '9966', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 559;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-21' WHERE facture_id = '104_559';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-04-22' WHERE affaire_id = 559;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-24', motif_annulation = 'réalisation ratée' WHERE affaire_id = 559;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (560, 95, 1, 3, '2023-01-06', '324220230560');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-23' WHERE affaire_id = 560;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('95_560', 560, '2023-02-27', '2023-03-27', '27988', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-02', motif_annulation = 'non paiement coté client' WHERE affaire_id = 560;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (560, 560, NULL, 'non reussi', '2023-03-02');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (561, 145, 1, 4, '2023-10-30', '324320230561');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-10' WHERE affaire_id = 561;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('145_561', 561, '2024-01-15', '2024-02-15', '28478', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-21', motif_annulation = 'non paiement coté client' WHERE affaire_id = 561;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (561, 561, NULL, 'non reussi', '2024-01-21');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (562, 153, 1, 3, '2022-04-20', '324220220562');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-12', date_etude = '2022-05-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 562;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (563, 140, 1, 3, '2023-02-23', '324220230563');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-04', date_etude = '2023-03-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 563;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (564, 145, 1, 3, '2023-02-23', '324220230564');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-24' WHERE affaire_id = 564;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('145_564', 564, '2023-02-26', '2023-03-26', '858', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 564;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-02' WHERE facture_id = '145_564';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-05', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 564;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (564, '145_564', '2023-03-07', '858');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (565, 202, 1, 1, '2022-07-28', '324020220565');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-29', date_etude = '2022-09-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 565;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (566, 117, 1, 4, '2022-02-13', '324320220566');
UPDATE Affaire SET status_id = 2, date_etude = '2022-02-27' WHERE affaire_id = 566;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('117_566', 566, '2022-03-09', '2022-04-09', '12811', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 566;
UPDATE Facture SET status = 'paye', date_paiement = '2022-03-10' WHERE facture_id = '117_566';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-13', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 566;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (566, '117_566', '2022-03-18', '12811');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (567, 189, 1, 4, '2022-07-05', '324320220567');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-12' WHERE affaire_id = 567;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('189_567', 567, '2022-08-14', '2022-09-14', '30171', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 567;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (567, 567, NULL, 'non reussi', '2022-08-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (568, 72, 1, 5, '2022-11-12', '324420220568');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-16', date_etude = '2023-01-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 568;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (569, 62, 1, 4, '2022-07-02', '324320220569');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-22' WHERE affaire_id = 569;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('62_569', 569, '2022-09-29', '2022-10-29', '920', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 569;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-05' WHERE facture_id = '62_569';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-09', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 569;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (569, '62_569', '2022-10-14', '920');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (570, 177, 1, 5, '2022-05-23', '324420220570');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-24', date_etude = '2022-06-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 570;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (571, 272, 1, 1, '2022-11-29', '324020220571');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-19' WHERE affaire_id = 571;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('272_571', 571, '2022-12-21', '2023-01-21', '17821', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-26', motif_annulation = 'non paiement coté client' WHERE affaire_id = 571;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (571, 571, NULL, 'non reussi', '2022-12-26');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (572, 179, 1, 3, '2022-10-31', '324220220572');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-07' WHERE affaire_id = 572;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('179_572', 572, '2022-11-10', '2022-12-10', '9277', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 572;
UPDATE Facture SET status = 'paye', date_paiement = '2022-11-12' WHERE facture_id = '179_572';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-11-17' WHERE affaire_id = 572;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-21', motif_annulation = 'réalisation ratée' WHERE affaire_id = 572;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (573, 209, 1, 5, '2023-06-10', '324420230573');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-25' WHERE affaire_id = 573;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('209_573', 573, '2023-09-03', '2023-10-03', '27709', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 573;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (573, 573, NULL, 'non reussi', '2023-09-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (574, 179, 1, 4, '2022-03-22', '324320220574');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-25', date_etude = '2022-05-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 574;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (575, 242, 1, 4, '2022-11-01', '324320220575');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-06' WHERE affaire_id = 575;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('242_575', 575, '2022-12-10', '2023-01-10', '17019', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-16', motif_annulation = 'non paiement coté client' WHERE affaire_id = 575;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (575, 575, NULL, 'non reussi', '2022-12-16');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (576, 190, 1, 5, '2023-07-24', '324420230576');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-02', date_etude = '2023-08-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 576;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (577, 15, 1, 5, '2023-02-16', '324420230577');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-12' WHERE affaire_id = 577;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('15_577', 577, '2023-05-14', '2023-06-14', '14575', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 577;
UPDATE Facture SET status = 'paye', date_paiement = '2023-05-21' WHERE facture_id = '15_577';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-26', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 577;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (577, '15_577', '2023-05-30', '14575');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (578, 108, 1, 4, '2023-03-07', '324320230578');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-01' WHERE affaire_id = 578;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('108_578', 578, '2023-05-10', '2023-06-10', '6341', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-18', motif_annulation = 'non paiement coté client' WHERE affaire_id = 578;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (578, 578, NULL, 'non reussi', '2023-05-18');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (579, 149, 1, 1, '2023-10-01', '324020230579');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-12' WHERE affaire_id = 579;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('149_579', 579, '2023-11-18', '2023-12-18', '978', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 579;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-22' WHERE facture_id = '149_579';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-24', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 579;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (579, '149_579', '2023-11-28', '978');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (580, 295, 1, 2, '2023-11-04', '324120230580');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-28' WHERE affaire_id = 580;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('295_580', 580, '2024-01-29', '2024-02-29', '23208', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 580;
UPDATE Facture SET status = 'paye', date_paiement = '2024-02-04' WHERE facture_id = '295_580';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-07', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 580;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (580, '295_580', '2024-02-10', '23208');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (581, 209, 1, 2, '2023-09-08', '324120230581');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-05', date_etude = '2023-10-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 581;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (582, 251, 1, 5, '2023-10-16', '324420230582');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-01' WHERE affaire_id = 582;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('251_582', 582, '2024-01-05', '2024-02-05', '3736', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 582;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-12' WHERE facture_id = '251_582';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2024-01-15' WHERE affaire_id = 582;
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-20', motif_annulation = 'réalisation ratée' WHERE affaire_id = 582;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (583, 276, 1, 1, '2022-08-18', '324020220583');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-28', date_etude = '2022-09-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 583;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (584, 233, 1, 5, '2022-06-03', '324420220584');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-12' WHERE affaire_id = 584;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('233_584', 584, '2022-07-19', '2022-08-19', '14774', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 584;
UPDATE Facture SET status = 'paye', date_paiement = '2022-07-23' WHERE facture_id = '233_584';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-24', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 584;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (584, '233_584', '2022-07-25', '14774');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (585, 46, 1, 3, '2022-07-16', '324220220585');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-25', date_etude = '2022-08-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 585;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (586, 68, 1, 4, '2022-01-30', '324320220586');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-12', date_etude = '2022-03-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 586;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (587, 298, 1, 1, '2022-08-25', '324020220587');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-19' WHERE affaire_id = 587;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('298_587', 587, '2022-11-27', '2022-12-27', '9584', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 587;
UPDATE Facture SET status = 'paye', date_paiement = '2022-11-29' WHERE facture_id = '298_587';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-12-01' WHERE affaire_id = 587;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-12-04' WHERE affaire_id = 587;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 587;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (588, 282, 1, 4, '2023-10-02', '324320230588');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-14' WHERE affaire_id = 588;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('282_588', 588, '2023-11-24', '2023-12-24', '8091', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-27', motif_annulation = 'non paiement coté client' WHERE affaire_id = 588;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (588, 588, NULL, 'non reussi', '2023-11-27');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (589, 236, 1, 1, '2022-10-12', '324020220589');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-17' WHERE affaire_id = 589;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('236_589', 589, '2023-01-24', '2023-02-24', '20022', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-30', motif_annulation = 'non paiement coté client' WHERE affaire_id = 589;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (589, 589, NULL, 'non reussi', '2023-01-30');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (590, 282, 1, 4, '2023-02-07', '324320230590');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-29' WHERE affaire_id = 590;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('282_590', 590, '2023-03-31', '2023-05-01', '9266', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 590;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-10' WHERE facture_id = '282_590';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-14', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 590;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (590, '282_590', '2023-04-17', '9266');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (591, 50, 1, 3, '2023-04-06', '324220230591');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-25' WHERE affaire_id = 591;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('50_591', 591, '2023-06-29', '2023-07-29', '2703', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-01', motif_annulation = 'non paiement coté client' WHERE affaire_id = 591;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (591, 591, NULL, 'non reussi', '2023-07-01');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (592, 14, 1, 2, '2022-07-29', '324120220592');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-06' WHERE affaire_id = 592;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('14_592', 592, '2022-09-08', '2022-10-08', '6653', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 592;
UPDATE Facture SET status = 'paye', date_paiement = '2022-09-18' WHERE facture_id = '14_592';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-22', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 592;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (592, '14_592', '2022-09-25', '6653');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (593, 296, 1, 3, '2023-04-14', '324220230593');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-20' WHERE affaire_id = 593;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('296_593', 593, '2023-05-30', '2023-06-30', '12489', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 593;
UPDATE Facture SET status = 'paye', date_paiement = '2023-06-01' WHERE facture_id = '296_593';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-06-04' WHERE affaire_id = 593;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-06-07' WHERE affaire_id = 593;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 593;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (594, 202, 1, 2, '2022-10-31', '324120220594');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-12' WHERE affaire_id = 594;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('202_594', 594, '2023-01-13', '2023-02-13', '10073', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 594;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (594, 594, NULL, 'non reussi', '2023-01-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (595, 169, 1, 3, '2023-02-09', '324220230595');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-19', date_etude = '2023-02-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 595;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (596, 298, 1, 1, '2022-12-12', '324020220596');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-21' WHERE affaire_id = 596;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('298_596', 596, '2023-01-31', '2023-03-03', '31001', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 596;
UPDATE Facture SET status = 'paye', date_paiement = '2023-02-09' WHERE facture_id = '298_596';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-02-12' WHERE affaire_id = 596;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-02-16' WHERE affaire_id = 596;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 596;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (597, 167, 1, 4, '2023-03-30', '324320230597');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-25', date_etude = '2023-05-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 597;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (598, 224, 1, 2, '2022-08-01', '324120220598');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-08' WHERE affaire_id = 598;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('224_598', 598, '2022-09-13', '2022-10-13', '11282', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 598;
UPDATE Facture SET status = 'paye', date_paiement = '2022-09-17' WHERE facture_id = '224_598';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-09-21' WHERE affaire_id = 598;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-09-23' WHERE affaire_id = 598;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 598;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (599, 55, 1, 1, '2023-10-26', '324020230599');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-25' WHERE affaire_id = 599;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('55_599', 599, '2023-12-29', '2024-01-29', '1424', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 599;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-03' WHERE facture_id = '55_599';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-05', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 599;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (599, '55_599', '2024-01-08', '1424');
