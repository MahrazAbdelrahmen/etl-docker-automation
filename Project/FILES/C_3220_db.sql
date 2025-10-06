\l
\c c_3220_db


CREATE TABLE Region (
    region_id INT PRIMARY KEY NOT NULL,
    nom_region VARCHAR(100) NOT NULL,
    code_region INT NOT NULL UNIQUE
);

INSERT INTO Region (region_id, nom_region, code_region)
VALUES (3, 'C', 3220);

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


INSERT INTO District (district_id, nom_district, code_district, region_id) VALUES (1, 'Sidi Aissa', 003221, 3);
INSERT INTO District (district_id, nom_district, code_district, region_id) VALUES (2, 'Taouzianat', 003222, 3);
INSERT INTO District (district_id, nom_district, code_district, region_id) VALUES (3, 'Ain Temouchent', 003223, 3);
INSERT INTO District (district_id, nom_district, code_district, region_id) VALUES (4, 'Ain-Defla', 003224, 3);
INSERT INTO District (district_id, nom_district, code_district, region_id) VALUES (5, 'Haraza', 003225, 3);
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (1, 'Leuschke-Dare');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (2, '"Feeney, Schmidt and Howell"');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (3, 'Roob-Dooley');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (4, 'Bogan-Schaden');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (5, 'Brakus Group');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (6, '"Bergnaum, Cartwright and Koss"');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (7, 'Rutherford-Bergstrom');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (8, 'Pagac Group');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (9, 'Braun-Brekke');
INSERT INTO Entreprise (entreprise_id, nom_entreprise) VALUES (10, 'Barton and Sons');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (1, '506844204575547736', 'Austing Elsbeth', 'Ouled Moumen', '0495497923');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (2, '868849432780963979', 'Sugg Forest', 'Tamtert', '0298011603');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (3, '299375605983088234', 'Urwen Branden', 'Si Abdelghani', '0274149925');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (4, '937491603838718830', 'Lintot Jeno', 'Stidia', '0461057997');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (5, '435875563795866465', 'Hamman Constancia', 'Ensigha', '071017943');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (6, '453944682921374055', 'Wooding Georgeanna', 'Kais', '0322293358');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (7, '251593942232918291', 'Cockney Natalee', 'Chigara', '0435142779');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (8, '302584492965332586', 'Cotsford Ida', 'Mansourah', '0454999872');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (9, '682905807305565592', 'Fusco Kai', 'Guerrouaou', '0357564422');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (10, '254595089547485744', 'Zecchinii Joell', 'Ouarizane', '0331569999');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (11, '381611041147154847', 'Gabbat Aluino', 'Hassi Ben Abdellah', '0275484527');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (12, '764185664912081927', 'Barkley Theobald', 'Hassasna', '0457119176');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (13, '780788805092434300', 'Zupone Alberto', 'Lamtar', '072649454');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (14, '372412831671445239', 'Franz Mabel', 'Benhar', '064087769');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (15, '132745326015074480', 'Eshelby Felisha', 'Sidi Ameur', '0352411005');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (16, '261488618615174823', 'Mattiazzi Tuck', 'Mendes', '0495833567');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (17, '584242565908684015', 'Iannitti Constancia', 'Kherrata', '0325603164');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (18, '309799658264715591', 'Crowder Link', 'Bousselam', '0348929062');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (19, '827229194945725691', 'Foulis Aleda', 'Bendaoud', '0376011030');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (20, '432893652921359054', 'Bysh Celestyn', 'Batna', '0467655429');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (21, '501271206078042317', 'Rice Cointon', 'Chentouf', '0328091982');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (22, '281229887811159178', 'Heindrich Peirce', 'Rosfa', '0363873206');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (23, '843076052744154707', 'Sextone Florie', 'Rosfa', '0298557312');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (24, '892982995120743163', 'Royl Shelden', 'Timoudi', '0268348187');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (25, '388473525452196183', 'Rupert Clywd', 'Sidi Rached', '0299359986');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (26, '182106243536187440', 'Saiger Denney', 'Lahmar', '0368874536');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (27, '812104876005762925', 'Heino Alys', 'Larbaa', '0368903248');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (28, '860281444984639891', 'Ahearne Emalee', 'Timiaouine', '0377337495');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (29, '253883693534988555', 'Polo Pammy', 'Zahana', '0343268676');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (30, '296547752559848315', 'Petrello Darrin', 'Chorfa', '0292684704');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (31, '828003355091734546', 'Bugler Collette', 'Benhar', '0496951763');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (32, '430771986805916765', 'Eilers Corliss', 'Sidi Khaled', '0434489583');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (33, '724701267081712710', 'Mandell Ivette', 'Ain Fezza', '0383987946');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (34, '730381917235101935', 'Truin Nari', 'Sidi Abdeldjebar', '0329070052');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (35, '475705855050349142', 'Gilfether Katha', 'Bouda', '0466134658');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (36, '190184540268424656', 'last_name Matilde', 'Hadjret Ennous', '065971271');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (37, '362414358976708926', 'Truin Padriac', 'El Hassi', '0248339335');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (38, '817672543804202733', 'Cicutto Myrah', 'Benian', '0389406307');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (39, '762669926167883076', 'Willcott Nichol', 'Ngoussa', '0499809785');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (40, '590717916818464657', 'Kettlestringes Rinaldo', 'Morsott', '0438567195');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (41, '802858105257270393', 'Lambourn Cyrillus', 'Sidi Boutouchent', '0489350315');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (42, '503682741110423560', 'Horley Hamel', 'Oued Nini', '0328512690');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (43, '521292682177250981', 'MacLoughlin Nathalia', 'Benairia', '0263218376');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (44, '877579643433577463', 'Costain Biddy', 'Larbaa', '0433494941');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (45, '502960112805462628', 'Muscott Cornelle', 'Khemisti', '0431712560');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (46, '513129245091462844', 'MacChaell Devin', 'Breira', '064082902');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (47, '926882836994149467', 'Sunderland Lin', 'Hassi Zahana', '0277696948');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (48, '441292322175941896', 'Currell Riane', 'El Mechira', '0368053418');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (49, '910245030791840235', 'Crampton Joachim', 'Chetma', '0489167945');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (50, '457389194533414976', 'Thaller Inigo', 'Sidi-Amar', '0462889781');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (51, '414459112976921410', 'Gainfort Maxine', 'El Annasseur', '0467466173');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (52, '800758721361416344', 'Deyenhardt Philippa', 'Ras El Miad', '0382900098');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (53, '833685605785497740', 'Dosdale Broderic', 'El Oueldja', '0392806969');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (54, '835631486357226362', 'Gianilli Chastity', 'Ouled Moussa', '0469889520');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (55, '991367438719756699', 'Purton Nathanial', 'Youssoufia', '0349496349');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (56, '117545729532112129', 'Bernard Harwell', 'Boumerdes', '0298493142');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (57, '552884181600370941', 'Mawson Marlyn', 'Rebaia', '0494319717');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (58, '776253347446897388', 'Clynmans Gottfried', 'Ain Djasser', '0374153922');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (59, '602635441876883376', 'Scamp Modestine', 'Ain El Hadjel', '0465589756');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (60, '611452706457924674', 'Horley Terrye', 'Taxlent', '0387411777');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (61, '904797606977104409', 'Sturgis Jill', 'Ras El Ma', '0398071986');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (62, '694251840575533099', 'Sparshott Douglas', 'Zaouia El Abidia', '0359726094');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (63, '308728480454632735', 'Dionisetto Paton', 'Zaarouria', '0265347960');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (64, '793142214390629651', 'Wooding Kit', 'Tamsa', '0345162954');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (65, '237151586392521771', 'Haw Minetta', 'Djemaa Ouled Cheikh', '0246948643');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (66, '801123846085303479', 'Collibear Philippa', 'Meftah', '0454244873');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (67, '186910457826027173', 'Dragonette Portia', 'El-Oued', '0328429407');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (68, '418015679231725113', 'Alabastar Jana', 'Mekhadma', '0436210273');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (69, '164588184525357615', 'Brach Paquito', 'El Menaouer', '0326123182');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (70, '888835835388402782', 'Estrella Modesta', 'Bourkika', '0327578817');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (71, '270970018281237164', 'Arrault Eliza', 'Zaouia El Abidia', '0438518940');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (72, '733210301913524292', 'Corris Louise', 'Guelta Zerka', '0249015539');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (73, '869714797372552518', 'Swadlinge Bart', 'Larhat', '0385741527');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (74, '343486173330804627', 'Lambourn Candace', 'Sidi Ziane', '0373613970');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (75, '913577387228216199', 'Dragonette Glen', 'Dhaya', '0258902222');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (76, '810684200291752077', 'Dauber Inglebert', 'Tamsa', '0399922517');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (77, '378439960239106938', 'Kinsey Antonio', 'El Bnoud', '0494299597');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (78, '977657523845979833', 'Blazejewski Irvine', 'Ain El Arbaa', '0374216691');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (79, '285706255920030190', 'Bucklan Marvin', 'Bitam', '0257184524');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (80, '428591167768580540', 'Robker Karoly', 'Sidi-Embarek', '0377621681');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (81, '355609269090444690', 'Santarelli Cordi', 'Bir Haddada', '0388370316');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (82, '621781729034239148', 'Koeppe Ursola', 'Colla', '0453868772');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (83, '224946990226566557', 'Jeves Aleda', 'Barika', '0454701172');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (84, '440873425823130539', 'Esslement Michael', 'Oum Laadham', '0345580516');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (85, '450751054406247057', 'Mandell Rikki', 'Sendjas', '0342896568');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (86, '214987324079974739', 'Klazenga Jeno', 'Babor', '0268959436');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (87, '752336004191640277', 'Corse Stirling', 'Sidi Khelifa', '0297509382');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (88, '821348203608725779', 'Clabburn Elva', 'Ain Fezza', '0434686376');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (89, '737566121705702582', 'DeAth Beniamino', 'Beni-Abbes', '0488484364');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (90, '845574500149174499', 'Cotterrill Sheppard', 'El Feidh', '0248162079');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (91, '132488851787960416', 'Scholer Graeme', 'El Hadjar', '0297095576');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (92, '406366654565408364', 'Challender Mindy', 'Boukhelifa', '0349602898');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (93, '653458150458370041', 'Wheelan Maureene', 'Ain-Zaouia', '0322642952');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (94, '623364082563173929', 'Daniele Giavani', 'Temacine', '0491621215');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (95, '872276649171677429', 'Lambourn Laurens', 'Brezina', '0279007533');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (96, '175520484705875562', 'Greveson Meir', 'Ain Fekan', '0498503542');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (97, '169864803357308856', 'Netley Crissie', 'Boudjellil', '0354113709');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (98, '320291687752705483', 'Heathfield Karola', 'Bougtoub', '0387865210');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (99, '460349482616116791', 'Klimkin Crissie', 'Merahna', '0356439620');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (100, '625558473603016082', 'Trussman Vernor', 'Kaous', '0322151082');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (101, '793721822578992752', 'Zavattari Barrett', 'El Borma', '0341652004');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (102, '686789838327040334', 'Sharpless Alaine', 'Sidi Medjahed', '0439804457');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (103, '744443414535357819', 'Caffery Oriana', 'Beni Ilmane', '0325852802');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (104, '407780133804545941', 'MacWhan Gwendolin', 'Ibn Ziad', '0465353433');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (105, '699647310609300997', 'Kliment Ruggiero', 'Zelamta', '0267282764');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (106, '218497191906857183', 'Heed Byrle', 'Beni Rached', '0499038127');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (107, '456710224925924295', 'Braunes Kain', 'Bir Bouhouche', '0299815266');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (108, '956478115001069997', 'Lovstrom Dolley', 'Khenag Maoune', '064160508');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (109, '366465130927642093', 'Lanphier Shirlene', 'Ouled-Khodeir', '0458022309');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (110, '303332817744468919', 'Foxworthy Ranique', 'Sidi Mezghiche', '0365533507');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (111, '330370782784047739', 'Bagott Krystal', 'Bekkaria', '0412150334');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (112, '769236013697933595', 'Wybrow Elliott', 'Benabdelmalek Ramdane', '0383325532');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (113, '175532762265621702', 'Dobbyn Ursola', 'Oued El Ma', '0316536958');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (114, '869244680789158710', 'Markie Hermy', 'Chebli', '0382684042');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (115, '795716003427580005', 'Eburah Moishe', 'Zaccar', '0326860316');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (116, '995248071815511330', 'Litel Dun', 'Bou Ismail', '0461072835');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (117, '315565072607049491', 'Tarn Abdo', 'Chettia', '0295115717');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (118, '244916811373800168', 'Klousner Janet', 'Bouda', '0317345980');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (119, '364909073342490116', 'Mashal Moina', 'Maala', '0465155008');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (120, '106354670569370536', 'Aucock Kitti', 'Timimoun', '0318930653');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (121, '600779241356869234', 'Tardiff Hill', 'Hussein Dey', '0291503292');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (122, '320622075367629579', 'Santarelli Phillie', 'Tazgait', '0487561870');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (123, '781887917797990036', 'Koch Robin', 'Draa-Ben-Khedda', '0248779721');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (124, '966822878966273941', 'MacNair Deane', 'Oued Sebbah', '0389780267');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (125, '350819512868105842', 'Frier Arny', 'Mouzaia', '0377867913');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (126, '814160845311455557', 'Burgise Nari', 'Ain El Berda', '0269415769');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (127, '409673061981584507', 'Phizaclea Ernesta', 'Ait Boumahdi', '0331279784');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (128, '184169017024482642', 'Stegel Eve', 'El Hachem', '0462244245');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (129, '108721990146717375', 'Cobbold Francesca', 'Bougara', '0372937473');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (130, '601156290273878386', 'Aspinal Martino', 'Lahlef', '0498257647');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (131, '267817297931226170', 'Elsby Evin', 'Illizi', '0495824782');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (132, '826790653606582033', 'Peatman Tammi', 'Dahmouni', '0391108625');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (133, '405523068930957737', 'Iban Riannon', 'Slim', '0419812862');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (134, '907441841202753503', 'Rivalant Fey', 'Ras El Agba', '0317365900');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (135, '502670265984098733', 'Antrag Sheff', 'Hadjadj', '0431691854');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (136, '196201845246674825', 'Pashby Amberly', 'El Ouata', '0492707656');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (137, '899226262860420174', 'Tregent Renard', 'Oued El Aneb', '0278412479');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (138, '621945559500147766', 'Blazejewski Juditha', 'Zeribet El Oued', '0351895265');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (139, '783145395560918333', 'Jouannot Beckie', 'Telidjen', '0375517491');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (140, '687008631549235698', 'Prestland Deny', 'Amourah', '0492139859');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (141, '512721955764896245', 'McLeish Nichol', 'Iferhounene', '0394303431');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (142, '280952289010016897', 'Lindemann Leonardo', 'Djerma', '0274975376');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (143, '767019298134574998', 'Ingamells Xaviera', 'Ouled Rechache', '0277466604');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (144, '268850885074072103', 'Forrestall Orrin', 'El Mezeraa', '0378136234');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (145, '825491220949239293', 'Lorrimer Genny', 'Ain Sidi Ali', '0323483242');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (146, '213247569819726835', 'Purton Ali', 'Boudouaou', '0435058428');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (147, '530425765714862221', 'Kennewell Sibylla', 'Ibn Ziad', '0265746739');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (148, '642736163361263831', 'Pavese Fairleigh', 'Tazmalt', '0375902957');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (149, '834242082732257752', 'Eley Hilde', 'Djezzar', '0461200731');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (150, '823449829968101510', 'Wigfall Rubi', 'Ouled Kihal', '0398233903');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (151, '775443935009422033', 'Duck Megan', 'Chahna', '0351393741');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (152, '213426018492772818', 'Conerding Lurline', 'Ain Chouhada', '0464597669');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (153, '530902685621916186', 'Wheelan Joachim', 'Bordj El Bahri', '077429251');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (154, '803112995859232002', 'Adamiak Celestyn', 'Khraissia', '0366005473');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (155, '383921868159022158', 'Clabburn Flossy', 'Beni Amrane', '0498148345');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (156, '116656355765755177', 'Dealtry Shae', 'Oued El Alleug', '0491198587');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (157, '892800591094394854', 'Poulter Cyrillus', 'Still', '0359482443');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (158, '595312429023970204', 'Klulisek Sharlene', 'Timiaouine', '0318344253');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (159, '736239248179908082', 'Swallow Gerianna', 'Debdeb', '0371468475');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (160, '576844782341830674', 'La Vigne Ardith', 'Sidi Boussaid', '0372214004');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (161, '899025587451748842', 'Jaxon Hobart', 'El Fehoul', '0414382230');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (162, '807044638165480482', 'Elsby Philipa', 'Ouled Mimoun', '0292459271');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (163, '677221752707943192', 'Edmonson Emelina', 'Oued Fodda', '0349455160');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (164, '515411099847107085', 'Corse Martino', 'El-Amra', '0374627886');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (165, '206894679088080989', 'Cristou Griswold', 'Sidi Brahim', '0498186021');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (166, '787282584326736146', 'Andrieux Rollo', 'Hammam Debagh', '0389973534');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (167, '658500030596327820', 'Nangle Inna', 'Sali', '0265090698');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (168, '332538224011385127', 'Austing Hanna', 'Mouzaia', '0367659330');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (169, '834535881366122474', 'Brinson Tiffani', 'Tamzoura', '0276883306');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (170, '884995666060784692', 'Fruchon Nollie', 'Beni Mered', '0382086410');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (171, '716022180790477828', 'Macer Kay', 'Ain Azel', '0253375558');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (172, '950955367091500581', 'Colmore Selinda', 'Bordj Ghedir', '0465945482');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (173, '346982729465866096', 'MacNair Averil', 'Boufarik', '0262563287');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (174, '599249136256232992', 'Bourke Dede', 'Iferhounene', '0378192590');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (175, '523395132252988888', 'Dragonette Ginni', 'Meziraa', '0261259016');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (176, '283968508726024401', 'Block Gipsy', 'El Madher', '055957208');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (177, '516179417163163973', 'Jaxon Berta', 'Oued El Berdi', '0433839192');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (178, '490007259212416841', 'Sans Blane', 'Sidi Safi', '0268148524');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (179, '300377116376456547', 'Crowder Ebenezer', 'Ben Choud', '0266825886');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (180, '604668386717435602', 'Kunze Aubree', 'Ouled Tebben', '0496583530');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (181, '769142908447949529', 'Workman Ethelyn', 'Had Echkalla', '0415273199');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (182, '720152470278192146', 'Asman Glen', 'El Aricha', '0493579576');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (183, '399314930136944959', 'McLarnon Lew', 'Lahlef', '0461682119');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (184, '347056925787579698', 'Barter Morrie', 'Ain Oulmene', '0351384064');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (185, '900178283347820156', 'Blasius Sarina', 'Mcid', '0459432300');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (186, '874476298301298842', 'Baumadier Fedora', 'Guettara', '0492110676');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (187, '271156874576427315', 'Bauduccio Kristine', 'Khemis El Khechna', '0352895635');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (188, '709798224557510312', 'Barge Gardy', 'Saneg', '0264173847');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (189, '497604075648963699', 'Bourke Mindy', 'Bethioua', '0494897463');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (190, '908124095550443153', 'Pinnere Tony', 'Bekkaria', '0322582008');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (191, '841023204181521937', 'Heindrich Fredi', 'Charef', '0271559310');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (192, '963589907010306539', 'Attock Godfree', 'Cherchell', '0377112461');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (193, '199281807561571829', 'Arrault Mickie', 'Taoudmout', '0275323698');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (194, '161773427643856608', 'Orme Roseann', 'Djebabra', '0494202397');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (195, '222752073625734405', 'Girkins Douglas', 'Ouled Attia', '0498223152');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (196, '519130767499143013', 'Rigler Rinaldo', 'Boumerdes', '0494338672');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (197, '348779857756191415', 'Eke Luciana', 'Zouabi', '0434666533');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (198, '188037204558593430', 'Clemencon Carolynn', 'Gdyel', '0324624169');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (199, '139778444424811033', 'Pieracci Winthrop', 'Bordj El Bahri', '0388521787');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (200, '294196587133601515', 'Cady Kaile', 'Rechaiga', '0326970148');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (201, '699326910548262116', 'Chainey Cristina', 'Sougueur', '0259896591');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (202, '856222609093832966', 'Joiris Herbie', 'Sidi Slimane', '0343101832');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (203, '301552644890503022', 'Pilbeam Natalee', 'Rechaiga', '0317267577');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (204, '487715290948067852', 'Eley Merill', 'Ben Freha', '0377085429');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (205, '601346079932014594', 'Lamort Germaine', 'Beni Zmenzer', '0371245781');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (206, '357843163395002408', 'Luesley Abeu', 'El Hamdania', '0242407075');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (207, '105440246140741292', 'Froschauer Neille', 'Ain-Zaouia', '0492537167');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (208, '293208427498205751', 'Rosell Morrie', 'Zanet El Beida', '0371870078');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (209, '818425006690327822', 'Mandell Pacorro', 'El Harrach', '0259080140');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (210, '804519073915557310', 'Gabbat Fredrick', 'Telagh', '0463886037');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (211, '789985897176056380', 'Aucock Jermaine', 'Haraza', '0491596232');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (212, '253467718081877380', 'Rowlands Sayre', 'Oum Laadham', '0342403720');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (213, '775387803736567231', 'Bagott Luke', 'Bourkika', '0269014519');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (214, '459217298518928883', 'Roja Kingsly', 'Doucen', '0267135364');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (215, '535445265279428474', 'Rewcastle Margalit', 'Khemis-Miliana', '0257140246');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (216, '973366940656908187', 'Stanner Jermayne', 'Beni-Zikki', '0265803196');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (217, '236392357237117458', 'Playfair Myrah', 'Meziraa', '0322458343');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (218, '832518866034336967', 'Febry Gray', 'In Amenas', '0464688383');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (219, '125281678000256206', 'Iannello Hester', 'Dra El Caid', '067832973');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (220, '238252183553066474', 'MacMarcuis Dede', 'Boghni', '0458955685');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (221, '146359216797897257', 'Huc Shaylynn', 'El Kheiter', '0374478117');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (222, '846483273936570122', 'Eburah Cyrillus', 'Sellaoua Announa', '0469513889');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (223, '785422487464191263', 'Bunstone Gordy', 'Besbes', '0354368304');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (224, '366666919682307448', 'Fitzroy Tomasina', 'Oum El Djellil', '0496065842');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (225, '622673305512408181', 'Kennewell Sheena', 'Nadorah', '0453621182');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (226, '614861859328573717', 'Regis Lulita', 'Nesmot', '0467280725');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (227, '675595254133023285', 'Stops Diann', 'Had Echkalla', '0376386610');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (228, '901200532209131802', 'Estrella Gabriell', 'Ouled Mansour', '0371955092');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (229, '148977343890572257', 'Livermore Anna-diana', 'El Bnoud', '0412188592');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (230, '757483169041395145', 'Henriet Kit', 'Boufarik', '0273900169');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (231, '205404133805131465', 'Metcalf Dill', 'Ibn Ziad', '052440081');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (232, '815585412587262811', 'Harce Kriste', 'Ait-Yahia', '0384261796');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (233, '795184493857886517', 'Austing Ruggiero', 'Oulhaca El Gheraba', '0489106198');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (234, '784911837196952706', 'Harce Valeda', 'Naima', '0384438093');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (235, '541367867821216918', 'Flanaghan Karola', 'Ben Choud', '0328997349');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (236, '200725125696588572', 'Dannatt Danette', 'Taibet', '0379664234');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (237, '450698910184451996', 'Knightly Catha', 'Metarfa', '0436051967');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (238, '654142542017910464', 'Canas Amalita', 'Bab Ezzouar', '0454534975');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (239, '979791714353960291', 'Mainwaring Jackquelin', 'El Hacaiba', '0351339141');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (240, '304678677061020825', 'McCahill Winnie', 'Leghata', '0391270240');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (241, '504079022506257788', 'Sinson Karim', 'Ait Aggouacha', '0435751417');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (242, '222694519934798900', 'Hughill Josepha', 'Derrahi Bousselah', '0461013692');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (243, '901943966777809832', 'McDermid Lauralee', 'Chlef', '0492395393');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (244, '273202384355446065', 'Sarre Shena', 'Ain Guezzam', '0334594783');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (245, '453778786742344067', 'Bartlomiejczyk Cash', 'Ain Taghrout', '0483105251');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (246, '954816273046581652', 'How to preserve El', 'Beni Bahdel', '054431759');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (247, '209898205756494282', 'Cotterrill Adolphus', 'Lahmar', '0358394816');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (248, '138023627388020863', 'Cristofano Elora', 'Chettia', '0364569737');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (249, '239556200585076938', 'Veldstra Shena', 'Bouhanifia', '0498240412');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (250, '551445246600836786', 'Cosford Jaime', 'El Harrach', '0348693894');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (251, '792055411984076844', 'Van Geffen Dotty', 'El Haoudane', '0324503785');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (252, '658162503601151926', 'Olander Terrell', 'El Malabiod', '0336284204');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (253, '195534857435094147', 'Gainfort Kleon', 'Gosbat', '0265052301');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (254, '138733524004317497', 'Dyball Darda', 'Charef', '0464609131');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (255, '231150992324685516', 'Crampton Irita', 'Bordj Sabath', '0298664354');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (256, '948451487043982271', 'Maudlen Dulcinea', 'El Hadjadj', '0491606706');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (257, '484917106355568458', 'Costain Peirce', 'El Kharrouba', '0261200252');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (258, '135047444754981864', 'Beartup Diannne', 'Seghouane', '0414921170');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (259, '947161968414378681', 'Tuftin Royce', 'Cherchell', '0375063581');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (260, '818674065068584336', 'Vallender Byrann', 'Aougrout', '0431658773');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (261, '680426340182681287', 'Royl Elliott', 'Beni Rached', '0247053234');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (262, '639245800765232102', 'Yankin Derril', 'Ain Fetah', '0487292432');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (263, '229341731159897461', 'Ewols Natty', 'Oum Laadham', '0492829050');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (264, '645114199429179275', 'Pullman Byrann', 'Beni-Ounif', '0338631517');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (265, '923151290792175448', 'Joselson Costa', 'Faidh El Botma', '0358924337');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (266, '853734509689925410', 'Cotterrill Lee', 'Ouled Driss', '0482941249');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (267, '615850595605174021', 'Fomichkin Philipa', 'Mchouneche', '0342599503');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (268, '249688655224257687', 'Hawke Henri', 'Mtoussa', '0413856383');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (269, '437722918958949233', 'Gabbat Korey', 'El Aricha', '0466197560');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (270, '838980927802895398', 'Marple Crissie', 'Ouled Mansour', '064794592');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (271, '647515035698001105', 'Gunby Karoly', 'Bouinan', '0257078217');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (272, '292901242630545897', 'Gager Ettie', 'Dahra', '056226857');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (273, '166232717527963240', 'Bartlomiejczyk Inger', 'Sidi Chami', '0265690575');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (274, '107953586121616122', 'Everton Elora', 'Bordj El Haouass', '0391404078');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (275, '277978394188476578', 'Merrison Magdaia', 'Chabet El Ameur', '0262086659');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (276, '264787691830631704', 'Mounsie Brier', 'Ghebala', '0317015073');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (277, '120412265787896600', 'Ewols Philippa', 'Madna', '0369065118');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (278, '309831872145712508', 'Caslane Marie-ann', 'Ouled Chebel', '0266003549');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (279, '210935296027243616', 'Cejka Averil', 'Ain Bouziane', '0339210155');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (280, '435907208586082002', 'Truin Antonio', 'Ain-Torki', '0241140238');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (281, '310743035773874090', 'Klaes Dulcinea', 'Akfadou', '0336583405');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (282, '257398769715861594', 'Hurnell Currey', 'Sebt', '0299080697');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (283, '587384545812749718', 'Trever Alister', 'Sfisef', '0496121793');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (284, '132346530066168801', 'Pencost Georgeanna', 'Belaiba', '0488238825');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (285, '549494095414703886', 'Santarelli Liane', 'Rouissat', '0498030310');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (286, '690649189533881786', 'Littefair Marybelle', 'El Ayadi Barbes', '0354743227');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (287, '975262265596844951', 'Nester Laurence', 'El Ghedir', '0335963298');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (288, '727455899989439828', 'Maren Linell', 'Ouled Ammar', '0419960505');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (289, '840981754089861470', 'Haw Lorain', 'Naima', '0376197268');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (290, '672087776883256505', 'McSparran Korey', 'Chelghoum Laid', '0323134587');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (291, '156624368444014009', 'Sharpless Carmencita', 'Ain Amguel', '0299557911');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (292, '583793378957840402', 'Pinnijar Case', 'Dhayet Bendhahoua', '066491827');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (293, '645627983585783544', 'Orme Birch', 'Brida', '078954304');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (294, '298338085556474862', 'Benterman Denney', 'Birine', '0352094472');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (295, '670464434470146202', 'Amer Llewellyn', 'Benian', '0383722351');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (296, '883288849776657288', 'Jirusek Linea', 'Ouled Sabor', '0276753572');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (297, '920469748688914206', 'Stilling Duky', 'Merouana', '0439983386');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (298, '724312261503785534', 'Braidwood Alma', 'Beni Ouarsous', '0374394724');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (299, '537973760640484898', 'Gallaher Fey', 'Sidi Makhlouf', '0277965630');
INSERT INTO Client (client_id, code_client, nom, address, numero_telephone) VALUES (300, '419872395435015418', 'Langley Lyle', 'El Assafia', '077642678');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (0, 203, 1, 1, '2023-01-07', '322020230000');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-27' WHERE affaire_id = 0;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('203_0', 0, '2023-04-04', '2023-05-04', '31813', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-12', motif_annulation = 'non paiement coté client' WHERE affaire_id = 0;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (0, 0, NULL, 'non reussi', '2023-04-12');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (1, 280, 1, 4, '2023-03-31', '322320230001');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-10', date_etude = '2023-04-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 1;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (2, 50, 1, 1, '2022-11-19', '322020220002');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-30' WHERE affaire_id = 2;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('50_2', 2, '2022-12-03', '2023-01-03', '8508', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 2;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-13' WHERE facture_id = '50_2';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-17', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 2;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (2, '50_2', '2022-12-21', '8508');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (3, 200, 1, 1, '2022-04-11', '322020220003');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-02' WHERE affaire_id = 3;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('200_3', 3, '2022-07-06', '2022-08-06', '29620', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 3;
UPDATE Facture SET status = 'paye', date_paiement = '2022-07-10' WHERE facture_id = '200_3';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-12', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 3;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (3, '200_3', '2022-07-15', '29620');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (4, 144, 1, 2, '2023-05-29', '322120230004');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-28', date_etude = '2023-06-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 4;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (5, 135, 1, 3, '2023-02-28', '322220230005');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-26' WHERE affaire_id = 5;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('135_5', 5, '2023-03-28', '2023-04-28', '13568', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 5;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-30' WHERE facture_id = '135_5';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-01', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 5;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (5, '135_5', '2023-04-05', '13568');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (6, 218, 1, 5, '2023-08-10', '322420230006');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-06' WHERE affaire_id = 6;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('218_6', 6, '2023-10-07', '2023-11-07', '23852', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 6;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-11' WHERE facture_id = '218_6';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-12', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 6;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (6, '218_6', '2023-10-15', '23852');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (7, 242, 1, 3, '2023-01-20', '322220230007');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-29', date_etude = '2023-02-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 7;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (8, 72, 1, 3, '2022-02-12', '322220220008');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-13', date_etude = '2022-02-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 8;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (9, 17, 1, 5, '2023-01-23', '322420230009');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-17', date_etude = '2023-03-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 9;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (10, 297, 1, 4, '2022-09-17', '322320220010');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-13', date_etude = '2022-11-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 10;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (11, 15, 1, 1, '2023-10-30', '322020230011');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-05' WHERE affaire_id = 11;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('15_11', 11, '2023-11-07', '2023-12-07', '7592', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 11;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-15' WHERE facture_id = '15_11';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-18', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 11;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (11, '15_11', '2023-11-23', '7592');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (12, 112, 1, 2, '2023-05-15', '322120230012');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-29', date_etude = '2023-06-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 12;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (13, 186, 1, 5, '2023-09-11', '322420230013');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-22' WHERE affaire_id = 13;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('186_13', 13, '2023-09-28', '2023-10-28', '31808', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 13;
UPDATE Facture SET status = 'paye', date_paiement = '2023-09-29' WHERE facture_id = '186_13';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-10-01' WHERE affaire_id = 13;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-10-02' WHERE affaire_id = 13;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 13;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (14, 83, 1, 3, '2023-03-24', '322220230014');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-14', date_etude = '2023-05-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 14;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (15, 14, 1, 1, '2023-07-16', '322020230015');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-16' WHERE affaire_id = 15;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('14_15', 15, '2023-10-24', '2023-11-24', '2840', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-31', motif_annulation = 'non paiement coté client' WHERE affaire_id = 15;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (15, 15, NULL, 'non reussi', '2023-10-31');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (16, 213, 1, 3, '2022-04-25', '322220220016');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-03', date_etude = '2022-05-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 16;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (17, 9, 1, 3, '2022-10-17', '322220220017');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-23' WHERE affaire_id = 17;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('9_17', 17, '2022-10-25', '2022-11-25', '15735', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 17;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-27' WHERE facture_id = '9_17';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-10-30' WHERE affaire_id = 17;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-31', motif_annulation = 'réalisation ratée' WHERE affaire_id = 17;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (18, 244, 1, 2, '2022-02-21', '322120220018');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-19' WHERE affaire_id = 18;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('244_18', 18, '2022-03-28', '2022-04-28', '9379', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 18;
UPDATE Facture SET status = 'paye', date_paiement = '2022-03-31' WHERE facture_id = '244_18';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-04-01' WHERE affaire_id = 18;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-04-06' WHERE affaire_id = 18;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 18;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (19, 240, 1, 4, '2023-02-24', '322320230019');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-07', date_etude = '2023-03-03',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 19;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (20, 62, 1, 3, '2023-01-27', '322220230020');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-28' WHERE affaire_id = 20;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('62_20', 20, '2023-04-29', '2023-05-29', '14011', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-03', motif_annulation = 'non paiement coté client' WHERE affaire_id = 20;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (20, 20, NULL, 'non reussi', '2023-05-03');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (21, 52, 1, 5, '2023-12-03', '322420230021');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-06' WHERE affaire_id = 21;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('52_21', 21, '2024-01-12', '2024-02-12', '7430', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 21;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-21' WHERE facture_id = '52_21';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-25', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 21;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (21, '52_21', '2024-01-28', '7430');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (22, 135, 1, 2, '2022-03-27', '322120220022');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-29', date_etude = '2022-05-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 22;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (23, 277, 1, 2, '2023-11-03', '322120230023');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-19' WHERE affaire_id = 23;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('277_23', 23, '2023-12-21', '2024-01-21', '3507', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 23;
UPDATE Facture SET status = 'paye', date_paiement = '2023-12-25' WHERE facture_id = '277_23';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-12-26' WHERE affaire_id = 23;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-31', motif_annulation = 'réalisation ratée' WHERE affaire_id = 23;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (24, 21, 1, 1, '2023-01-16', '322020230024');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-04', date_etude = '2023-02-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 24;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (25, 201, 1, 5, '2023-07-17', '322420230025');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-15' WHERE affaire_id = 25;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('201_25', 25, '2023-10-20', '2023-11-20', '32354', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 25;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-21' WHERE facture_id = '201_25';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-23', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 25;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (25, '201_25', '2023-10-27', '32354');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (26, 289, 1, 4, '2023-06-27', '322320230026');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-13', date_etude = '2023-06-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 26;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (27, 171, 1, 2, '2023-04-05', '322120230027');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-17', date_etude = '2023-05-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 27;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (28, 97, 1, 5, '2023-07-20', '322420230028');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-10', date_etude = '2023-09-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 28;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (29, 83, 1, 1, '2023-02-19', '322020230029');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-28', date_etude = '2023-03-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 29;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (30, 246, 1, 1, '2022-08-26', '322020220030');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-01' WHERE affaire_id = 30;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('246_30', 30, '2022-12-03', '2023-01-03', '11659', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 30;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-10' WHERE facture_id = '246_30';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-11', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 30;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (30, '246_30', '2022-12-14', '11659');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (31, 219, 1, 5, '2022-12-04', '322420220031');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-10' WHERE affaire_id = 31;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('219_31', 31, '2023-01-15', '2023-02-15', '26183', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-17', motif_annulation = 'non paiement coté client' WHERE affaire_id = 31;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (31, 31, NULL, 'non reussi', '2023-01-17');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (32, 121, 1, 2, '2023-07-19', '322120230032');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-24', date_etude = '2023-08-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 32;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (33, 103, 1, 2, '2022-04-29', '322120220033');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-25' WHERE affaire_id = 33;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('103_33', 33, '2022-06-01', '2022-07-01', '32159', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 33;
UPDATE Facture SET status = 'paye', date_paiement = '2022-06-09' WHERE facture_id = '103_33';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-06-11' WHERE affaire_id = 33;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-06-16' WHERE affaire_id = 33;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 33;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (34, 264, 1, 5, '2022-06-27', '322420220034');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-18', date_etude = '2022-07-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 34;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (35, 171, 1, 3, '2022-02-05', '322220220035');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-22', date_etude = '2022-03-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 35;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (36, 111, 1, 1, '2022-10-20', '322020220036');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-03' WHERE affaire_id = 36;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('111_36', 36, '2022-11-11', '2022-12-11', '29757', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 36;
UPDATE Facture SET status = 'paye', date_paiement = '2022-11-12' WHERE facture_id = '111_36';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-11-16' WHERE affaire_id = 36;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-17', motif_annulation = 'réalisation ratée' WHERE affaire_id = 36;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (37, 157, 1, 5, '2023-02-18', '322420230037');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-10' WHERE affaire_id = 37;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('157_37', 37, '2023-04-11', '2023-05-11', '21941', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 37;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-13' WHERE facture_id = '157_37';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-18', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 37;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (37, '157_37', '2023-04-19', '21941');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (38, 200, 1, 1, '2022-05-05', '322020220038');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-12' WHERE affaire_id = 38;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('200_38', 38, '2022-06-18', '2022-07-18', '15440', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 38;
UPDATE Facture SET status = 'paye', date_paiement = '2022-06-21' WHERE facture_id = '200_38';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-06-26' WHERE affaire_id = 38;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-27', motif_annulation = 'réalisation ratée' WHERE affaire_id = 38;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (39, 231, 1, 1, '2022-03-12', '322020220039');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-07' WHERE affaire_id = 39;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('231_39', 39, '2022-06-09', '2022-07-09', '18684', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 39;
UPDATE Facture SET status = 'paye', date_paiement = '2022-06-16' WHERE facture_id = '231_39';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-18', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 39;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (39, '231_39', '2022-06-19', '18684');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (40, 257, 1, 2, '2023-08-27', '322120230040');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-25', date_etude = '2023-09-13',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 40;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (41, 237, 1, 5, '2022-01-07', '322420220041');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-24' WHERE affaire_id = 41;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('237_41', 41, '2022-03-25', '2022-04-25', '21970', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-29', motif_annulation = 'non paiement coté client' WHERE affaire_id = 41;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (41, 41, NULL, 'non reussi', '2022-03-29');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (42, 239, 1, 1, '2022-03-04', '322020220042');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-23' WHERE affaire_id = 42;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('239_42', 42, '2022-03-27', '2022-04-27', '25693', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-05', motif_annulation = 'non paiement coté client' WHERE affaire_id = 42;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (42, 42, NULL, 'non reussi', '2022-04-05');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (43, 110, 1, 1, '2022-11-01', '322020220043');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-04' WHERE affaire_id = 43;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('110_43', 43, '2022-12-09', '2023-01-09', '29517', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-12', motif_annulation = 'non paiement coté client' WHERE affaire_id = 43;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (43, 43, NULL, 'non reussi', '2022-12-12');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (44, 61, 1, 3, '2022-05-19', '322220220044');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-15', date_etude = '2022-06-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 44;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (45, 266, 1, 2, '2023-05-01', '322120230045');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-01' WHERE affaire_id = 45;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('266_45', 45, '2023-07-09', '2023-08-09', '17740', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 45;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-18' WHERE facture_id = '266_45';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-19', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 45;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (45, '266_45', '2023-07-20', '17740');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (46, 287, 1, 5, '2022-07-27', '322420220046');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-18' WHERE affaire_id = 46;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('287_46', 46, '2022-09-19', '2022-10-19', '5960', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-29', motif_annulation = 'non paiement coté client' WHERE affaire_id = 46;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (46, 46, NULL, 'non reussi', '2022-09-29');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (47, 162, 1, 5, '2023-02-24', '322420230047');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-29' WHERE affaire_id = 47;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('162_47', 47, '2023-04-01', '2023-05-01', '31533', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 47;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-03' WHERE facture_id = '162_47';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-04-04' WHERE affaire_id = 47;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-04-06' WHERE affaire_id = 47;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 47;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (48, 235, 1, 4, '2022-07-27', '322320220048');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-15' WHERE affaire_id = 48;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('235_48', 48, '2022-10-24', '2022-11-24', '32069', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-28', motif_annulation = 'non paiement coté client' WHERE affaire_id = 48;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (48, 48, NULL, 'non reussi', '2022-10-28');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (49, 287, 1, 5, '2022-05-03', '322420220049');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-11' WHERE affaire_id = 49;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('287_49', 49, '2022-08-13', '2022-09-13', '24961', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 49;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-19' WHERE facture_id = '287_49';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-08-23' WHERE affaire_id = 49;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-28', motif_annulation = 'réalisation ratée' WHERE affaire_id = 49;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (50, 52, 1, 5, '2023-08-22', '322420230050');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-21', date_etude = '2023-10-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 50;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (51, 82, 1, 5, '2022-08-14', '322420220051');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-21' WHERE affaire_id = 51;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('82_51', 51, '2022-08-28', '2022-09-28', '12615', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-29', motif_annulation = 'non paiement coté client' WHERE affaire_id = 51;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (51, 51, NULL, 'non reussi', '2022-08-29');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (52, 247, 1, 5, '2023-09-24', '322420230052');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-20', date_etude = '2023-10-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 52;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (53, 100, 1, 2, '2023-12-17', '322120230053');
UPDATE Affaire SET status_id = 2, date_etude = '2024-03-10' WHERE affaire_id = 53;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('100_53', 53, '2024-03-20', '2024-04-20', '28483', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 53;
UPDATE Facture SET status = 'paye', date_paiement = '2024-03-29' WHERE facture_id = '100_53';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-03', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 53;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (53, '100_53', '2024-04-05', '28483');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (54, 39, 1, 1, '2022-11-02', '322020220054');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-20' WHERE affaire_id = 54;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('39_54', 54, '2023-01-22', '2023-02-22', '9134', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 54;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-25' WHERE facture_id = '39_54';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-01-29' WHERE affaire_id = 54;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-01-30' WHERE affaire_id = 54;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 54;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (55, 132, 1, 1, '2022-08-27', '322020220055');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-20', date_etude = '2022-10-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 55;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (56, 248, 1, 1, '2022-02-13', '322020220056');
UPDATE Affaire SET status_id = 2, date_etude = '2022-02-28' WHERE affaire_id = 56;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('248_56', 56, '2022-03-01', '2022-04-01', '16227', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 56;
UPDATE Facture SET status = 'paye', date_paiement = '2022-03-08' WHERE facture_id = '248_56';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-03-12' WHERE affaire_id = 56;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-15', motif_annulation = 'réalisation ratée' WHERE affaire_id = 56;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (57, 62, 1, 1, '2022-08-25', '322020220057');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-06', date_etude = '2022-10-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 57;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (58, 99, 1, 1, '2022-10-13', '322020220058');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-05' WHERE affaire_id = 58;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('99_58', 58, '2023-01-13', '2023-02-13', '17646', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 58;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (58, 58, NULL, 'non reussi', '2023-01-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (59, 203, 1, 3, '2023-09-06', '322220230059');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-27', date_etude = '2023-10-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 59;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (60, 242, 1, 5, '2023-10-13', '322420230060');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-24' WHERE affaire_id = 60;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('242_60', 60, '2023-12-26', '2024-01-26', '15943', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-03', motif_annulation = 'non paiement coté client' WHERE affaire_id = 60;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (60, 60, NULL, 'non reussi', '2024-01-03');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (61, 145, 1, 3, '2022-04-19', '322220220061');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-24', date_etude = '2022-05-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 61;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (62, 163, 1, 1, '2023-04-29', '322020230062');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-30', date_etude = '2023-06-13',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 62;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (63, 152, 1, 4, '2023-07-29', '322320230063');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-02' WHERE affaire_id = 63;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('152_63', 63, '2023-10-11', '2023-11-11', '10346', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-14', motif_annulation = 'non paiement coté client' WHERE affaire_id = 63;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (63, 63, NULL, 'non reussi', '2023-10-14');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (64, 117, 1, 4, '2023-11-26', '322320230064');
UPDATE Affaire SET status_id = 2, date_etude = '2024-02-13' WHERE affaire_id = 64;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('117_64', 64, '2024-02-23', '2024-03-23', '4459', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-27', motif_annulation = 'non paiement coté client' WHERE affaire_id = 64;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (64, 64, NULL, 'non reussi', '2024-02-27');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (65, 47, 1, 5, '2022-05-15', '322420220065');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-28', date_etude = '2022-07-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 65;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (66, 58, 1, 3, '2023-04-22', '322220230066');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-11', date_etude = '2023-05-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 66;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (67, 67, 1, 1, '2022-08-31', '322020220067');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-07', date_etude = '2022-09-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 67;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (68, 29, 1, 2, '2023-03-09', '322120230068');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-07' WHERE affaire_id = 68;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('29_68', 68, '2023-04-11', '2023-05-11', '2316', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 68;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-17' WHERE facture_id = '29_68';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-04-20' WHERE affaire_id = 68;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-04-23' WHERE affaire_id = 68;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 68;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (69, 55, 1, 5, '2022-01-21', '322420220069');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-18', date_etude = '2022-01-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 69;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (70, 90, 1, 3, '2022-07-16', '322220220070');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-01' WHERE affaire_id = 70;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('90_70', 70, '2022-10-02', '2022-11-02', '30508', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 70;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-04' WHERE facture_id = '90_70';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-10-07' WHERE affaire_id = 70;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-12', motif_annulation = 'réalisation ratée' WHERE affaire_id = 70;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (71, 88, 1, 4, '2023-07-30', '322320230071');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-29', date_etude = '2023-09-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 71;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (72, 255, 1, 3, '2023-03-03', '322220230072');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-29' WHERE affaire_id = 72;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('255_72', 72, '2023-06-01', '2023-07-01', '27718', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 72;
UPDATE Facture SET status = 'paye', date_paiement = '2023-06-05' WHERE facture_id = '255_72';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-06-06' WHERE affaire_id = 72;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-09', motif_annulation = 'réalisation ratée' WHERE affaire_id = 72;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (73, 136, 1, 5, '2023-03-10', '322420230073');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-16' WHERE affaire_id = 73;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('136_73', 73, '2023-06-23', '2023-07-23', '30006', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 73;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-03' WHERE facture_id = '136_73';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-07', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 73;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (73, '136_73', '2023-07-08', '30006');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (74, 115, 1, 2, '2022-04-06', '322120220074');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-04', date_etude = '2022-06-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 74;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (75, 278, 1, 5, '2022-06-02', '322420220075');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-05' WHERE affaire_id = 75;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('278_75', 75, '2022-08-13', '2022-09-13', '5420', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-17', motif_annulation = 'non paiement coté client' WHERE affaire_id = 75;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (75, 75, NULL, 'non reussi', '2022-08-17');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (76, 86, 1, 1, '2023-04-14', '322020230076');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-07' WHERE affaire_id = 76;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('86_76', 76, '2023-05-11', '2023-06-11', '2618', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-14', motif_annulation = 'non paiement coté client' WHERE affaire_id = 76;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (76, 76, NULL, 'non reussi', '2023-05-14');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (77, 240, 1, 2, '2022-12-13', '322120220077');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-13' WHERE affaire_id = 77;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('240_77', 77, '2023-01-16', '2023-02-16', '12140', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 77;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-24' WHERE facture_id = '240_77';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-28', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 77;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (77, '240_77', '2023-01-29', '12140');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (78, 70, 1, 2, '2023-07-13', '322120230078');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-30' WHERE affaire_id = 78;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('70_78', 78, '2023-08-03', '2023-09-03', '651', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 78;
UPDATE Facture SET status = 'paye', date_paiement = '2023-08-12' WHERE facture_id = '70_78';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-15', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 78;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (78, '70_78', '2023-08-17', '651');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (79, 80, 1, 2, '2023-11-08', '322120230079');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-22', date_etude = '2023-12-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 79;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (80, 32, 1, 3, '2022-06-14', '322220220080');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-19', date_etude = '2022-07-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 80;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (81, 139, 1, 1, '2023-12-26', '322020230081');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-08-04', date_etude = '2024-02-13',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 81;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (82, 183, 1, 2, '2022-03-07', '322120220082');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-07', date_etude = '2022-03-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 82;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (83, 119, 1, 4, '2022-05-18', '322320220083');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-04', date_etude = '2022-06-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 83;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (84, 247, 1, 3, '2023-12-12', '322220230084');
UPDATE Affaire SET status_id = 2, date_etude = '2024-02-19' WHERE affaire_id = 84;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('247_84', 84, '2024-02-24', '2024-03-24', '11100', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-05', motif_annulation = 'non paiement coté client' WHERE affaire_id = 84;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (84, 84, NULL, 'non reussi', '2024-03-05');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (85, 82, 1, 2, '2023-03-25', '322120230085');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-27', date_etude = '2023-05-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 85;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (86, 243, 1, 2, '2022-05-16', '322120220086');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-27' WHERE affaire_id = 86;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('243_86', 86, '2022-08-03', '2022-09-03', '26454', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 86;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-10' WHERE facture_id = '243_86';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-08-12' WHERE affaire_id = 86;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-13', motif_annulation = 'réalisation ratée' WHERE affaire_id = 86;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (87, 28, 1, 4, '2022-06-19', '322320220087');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-11', date_etude = '2022-08-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 87;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (88, 248, 1, 1, '2022-07-25', '322020220088');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-16' WHERE affaire_id = 88;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('248_88', 88, '2022-08-18', '2022-09-18', '24241', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 88;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-22' WHERE facture_id = '248_88';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-08-23' WHERE affaire_id = 88;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-08-28' WHERE affaire_id = 88;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 88;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (89, 253, 1, 4, '2022-12-01', '322320220089');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-25' WHERE affaire_id = 89;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('253_89', 89, '2023-03-05', '2023-04-05', '10745', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-14', motif_annulation = 'non paiement coté client' WHERE affaire_id = 89;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (89, 89, NULL, 'non reussi', '2023-03-14');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (90, 118, 1, 2, '2023-09-04', '322120230090');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-24' WHERE affaire_id = 90;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('118_90', 90, '2023-12-04', '2024-01-04', '27702', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 90;
UPDATE Facture SET status = 'paye', date_paiement = '2023-12-10' WHERE facture_id = '118_90';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-12-15' WHERE affaire_id = 90;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-18', motif_annulation = 'réalisation ratée' WHERE affaire_id = 90;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (91, 104, 1, 3, '2022-12-08', '322220220091');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-28' WHERE affaire_id = 91;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('104_91', 91, '2023-03-05', '2023-04-05', '15116', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 91;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-09' WHERE facture_id = '104_91';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-13', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 91;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (91, '104_91', '2023-03-16', '15116');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (92, 123, 1, 1, '2022-08-13', '322020220092');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-28', date_etude = '2022-09-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 92;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (93, 42, 1, 5, '2023-09-22', '322420230093');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-27', date_etude = '2023-10-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 93;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (94, 198, 1, 5, '2022-11-26', '322420220094');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-16' WHERE affaire_id = 94;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('198_94', 94, '2022-12-26', '2023-01-26', '7957', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 94;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-01' WHERE facture_id = '198_94';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-03', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 94;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (94, '198_94', '2023-01-07', '7957');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (95, 226, 1, 4, '2022-11-11', '322320220095');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-18', date_etude = '2022-12-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 95;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (96, 71, 1, 2, '2023-06-23', '322120230096');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-16' WHERE affaire_id = 96;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('71_96', 96, '2023-08-24', '2023-09-24', '13718', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-02', motif_annulation = 'non paiement coté client' WHERE affaire_id = 96;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (96, 96, NULL, 'non reussi', '2023-09-02');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (97, 36, 1, 2, '2023-06-05', '322120230097');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-11' WHERE affaire_id = 97;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('36_97', 97, '2023-06-20', '2023-07-20', '28261', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 97;
UPDATE Facture SET status = 'paye', date_paiement = '2023-06-29' WHERE facture_id = '36_97';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-07-02' WHERE affaire_id = 97;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-07-06' WHERE affaire_id = 97;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 97;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (98, 269, 1, 1, '2023-09-25', '322020230098');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-22', date_etude = '2023-10-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 98;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (99, 226, 1, 4, '2023-01-13', '322320230099');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-22', date_etude = '2023-01-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 99;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (100, 219, 1, 3, '2023-12-19', '322220230100');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-27' WHERE affaire_id = 100;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('219_100', 100, '2024-02-04', '2024-03-04', '12715', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 100;
UPDATE Facture SET status = 'paye', date_paiement = '2024-02-08' WHERE facture_id = '219_100';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-10', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 100;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (100, '219_100', '2024-02-12', '12715');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (101, 68, 1, 1, '2023-06-24', '322020230101');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-12', date_etude = '2023-07-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 101;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (102, 4, 1, 4, '2022-07-13', '322320220102');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-26', date_etude = '2022-09-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 102;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (103, 43, 1, 2, '2022-02-02', '322120220103');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-11' WHERE affaire_id = 103;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('43_103', 103, '2022-04-19', '2022-05-19', '693', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 103;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-25' WHERE facture_id = '43_103';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-30', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 103;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (103, '43_103', '2022-05-05', '693');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (104, 252, 1, 4, '2023-01-13', '322320230104');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-31', date_etude = '2023-01-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 104;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (105, 158, 1, 1, '2023-07-30', '322020230105');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-04' WHERE affaire_id = 105;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('158_105', 105, '2023-08-11', '2023-09-11', '17153', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 105;
UPDATE Facture SET status = 'paye', date_paiement = '2023-08-12' WHERE facture_id = '158_105';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-08-16' WHERE affaire_id = 105;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-19', motif_annulation = 'réalisation ratée' WHERE affaire_id = 105;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (106, 42, 1, 5, '2022-05-03', '322420220106');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-08' WHERE affaire_id = 106;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('42_106', 106, '2022-07-12', '2022-08-12', '11802', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 106;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (106, 106, NULL, 'non reussi', '2022-07-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (107, 242, 1, 3, '2023-04-30', '322220230107');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-18' WHERE affaire_id = 107;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('242_107', 107, '2023-07-25', '2023-08-25', '18035', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-04', motif_annulation = 'non paiement coté client' WHERE affaire_id = 107;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (107, 107, NULL, 'non reussi', '2023-08-04');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (108, 25, 1, 2, '2022-12-08', '322120220108');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-30', date_etude = '2022-12-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 108;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (109, 294, 1, 1, '2022-10-14', '322020220109');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-09' WHERE affaire_id = 109;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('294_109', 109, '2022-11-13', '2022-12-13', '5347', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 109;
UPDATE Facture SET status = 'paye', date_paiement = '2022-11-23' WHERE facture_id = '294_109';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-24', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 109;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (109, '294_109', '2022-11-26', '5347');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (110, 32, 1, 2, '2023-07-08', '322120230110');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-07' WHERE affaire_id = 110;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('32_110', 110, '2023-10-14', '2023-11-14', '26047', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 110;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (110, 110, NULL, 'non reussi', '2023-10-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (111, 213, 1, 3, '2023-08-13', '322220230111');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-22', date_etude = '2023-08-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 111;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (112, 217, 1, 2, '2023-09-27', '322120230112');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-30' WHERE affaire_id = 112;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('217_112', 112, '2023-10-31', '2023-12-01', '11005', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-02', motif_annulation = 'non paiement coté client' WHERE affaire_id = 112;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (112, 112, NULL, 'non reussi', '2023-11-02');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (113, 122, 1, 2, '2023-08-07', '322120230113');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-13' WHERE affaire_id = 113;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('122_113', 113, '2023-09-22', '2023-10-22', '6731', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-26', motif_annulation = 'non paiement coté client' WHERE affaire_id = 113;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (113, 113, NULL, 'non reussi', '2023-09-26');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (114, 195, 1, 3, '2022-06-15', '322220220114');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-23' WHERE affaire_id = 114;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('195_114', 114, '2022-07-26', '2022-08-26', '19374', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 114;
UPDATE Facture SET status = 'paye', date_paiement = '2022-07-29' WHERE facture_id = '195_114';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-03', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 114;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (114, '195_114', '2022-08-05', '19374');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (115, 113, 1, 2, '2023-07-29', '322120230115');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-29', date_etude = '2023-09-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 115;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (116, 21, 1, 5, '2023-01-21', '322420230116');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-18', date_etude = '2023-03-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 116;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (117, 75, 1, 1, '2023-12-28', '322020230117');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-06-20', date_etude = '2024-01-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 117;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (118, 293, 1, 2, '2023-10-24', '322120230118');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-18', date_etude = '2023-11-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 118;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (119, 279, 1, 2, '2022-12-04', '322120220119');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-19' WHERE affaire_id = 119;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('279_119', 119, '2023-01-27', '2023-02-27', '11440', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-05', motif_annulation = 'non paiement coté client' WHERE affaire_id = 119;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (119, 119, NULL, 'non reussi', '2023-02-05');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (120, 164, 1, 5, '2022-11-11', '322420220120');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-13' WHERE affaire_id = 120;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('164_120', 120, '2022-11-17', '2022-12-17', '13519', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 120;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (120, 120, NULL, 'non reussi', '2022-11-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (121, 148, 1, 4, '2023-05-25', '322320230121');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-08' WHERE affaire_id = 121;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('148_121', 121, '2023-07-12', '2023-08-12', '9403', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 121;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-17' WHERE facture_id = '148_121';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-07-18' WHERE affaire_id = 121;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-07-21' WHERE affaire_id = 121;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 121;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (122, 88, 1, 2, '2023-02-22', '322120230122');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-21' WHERE affaire_id = 122;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('88_122', 122, '2023-04-27', '2023-05-27', '31945', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-04', motif_annulation = 'non paiement coté client' WHERE affaire_id = 122;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (122, 122, NULL, 'non reussi', '2023-05-04');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (123, 138, 1, 5, '2022-09-19', '322420220123');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-04', date_etude = '2022-11-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 123;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (124, 176, 1, 4, '2022-11-13', '322320220124');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-01' WHERE affaire_id = 124;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('176_124', 124, '2022-12-05', '2023-01-05', '30789', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 124;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-07' WHERE facture_id = '176_124';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-09', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 124;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (124, '176_124', '2022-12-12', '30789');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (125, 229, 1, 3, '2023-05-13', '322220230125');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-29' WHERE affaire_id = 125;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('229_125', 125, '2023-08-04', '2023-09-04', '21063', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 125;
UPDATE Facture SET status = 'paye', date_paiement = '2023-08-07' WHERE facture_id = '229_125';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-08-10' WHERE affaire_id = 125;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-12', motif_annulation = 'réalisation ratée' WHERE affaire_id = 125;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (126, 46, 1, 1, '2023-02-09', '322020230126');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-17' WHERE affaire_id = 126;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('46_126', 126, '2023-05-21', '2023-06-21', '1143', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 126;
UPDATE Facture SET status = 'paye', date_paiement = '2023-05-27' WHERE facture_id = '46_126';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-01', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 126;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (126, '46_126', '2023-06-06', '1143');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (127, 125, 1, 4, '2023-08-31', '322320230127');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-16' WHERE affaire_id = 127;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('125_127', 127, '2023-10-22', '2023-11-22', '1782', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 127;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-27' WHERE facture_id = '125_127';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-29', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 127;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (127, '125_127', '2023-11-01', '1782');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (128, 107, 1, 1, '2023-05-27', '322020230128');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-02', date_etude = '2023-07-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 128;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (129, 24, 1, 2, '2022-01-27', '322120220129');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-08' WHERE affaire_id = 129;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('24_129', 129, '2022-04-13', '2022-05-13', '9499', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 129;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-19' WHERE facture_id = '24_129';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-04-21' WHERE affaire_id = 129;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-26', motif_annulation = 'réalisation ratée' WHERE affaire_id = 129;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (130, 208, 1, 1, '2023-07-10', '322020230130');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-10' WHERE affaire_id = 130;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('208_130', 130, '2023-10-12', '2023-11-12', '12024', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 130;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (130, 130, NULL, 'non reussi', '2023-10-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (131, 11, 1, 3, '2022-08-11', '322220220131');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-14', date_etude = '2022-09-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 131;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (132, 37, 1, 2, '2022-05-28', '322120220132');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-26' WHERE affaire_id = 132;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('37_132', 132, '2022-08-29', '2022-09-29', '15760', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-03', motif_annulation = 'non paiement coté client' WHERE affaire_id = 132;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (132, 132, NULL, 'non reussi', '2022-09-03');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (133, 249, 1, 2, '2022-04-11', '322120220133');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-04', date_etude = '2022-05-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 133;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (134, 265, 1, 4, '2022-08-18', '322320220134');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-28' WHERE affaire_id = 134;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('265_134', 134, '2022-10-06', '2022-11-06', '5494', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 134;
UPDATE Facture SET status = 'paye', date_paiement = '2022-10-10' WHERE facture_id = '265_134';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-10-15' WHERE affaire_id = 134;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-10-18' WHERE affaire_id = 134;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 134;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (135, 254, 1, 3, '2022-08-29', '322220220135');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-03' WHERE affaire_id = 135;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('254_135', 135, '2022-12-11', '2023-01-11', '9246', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 135;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-14' WHERE facture_id = '254_135';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-17', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 135;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (135, '254_135', '2022-12-21', '9246');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (136, 175, 1, 4, '2023-10-10', '322320230136');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-02' WHERE affaire_id = 136;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('175_136', 136, '2024-01-05', '2024-02-05', '31939', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-14', motif_annulation = 'non paiement coté client' WHERE affaire_id = 136;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (136, 136, NULL, 'non reussi', '2024-01-14');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (137, 275, 1, 3, '2022-10-25', '322220220137');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-14', date_etude = '2022-11-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 137;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (138, 92, 1, 2, '2022-01-29', '322120220138');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-02' WHERE affaire_id = 138;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('92_138', 138, '2022-04-08', '2022-05-08', '24002', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 138;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-12' WHERE facture_id = '92_138';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-15', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 138;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (138, '92_138', '2022-04-17', '24002');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (139, 94, 1, 5, '2022-08-29', '322420220139');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-14' WHERE affaire_id = 139;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('94_139', 139, '2022-11-17', '2022-12-17', '26384', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-18', motif_annulation = 'non paiement coté client' WHERE affaire_id = 139;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (139, 139, NULL, 'non reussi', '2022-11-18');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (140, 35, 1, 1, '2023-03-30', '322020230140');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-28', date_etude = '2023-04-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 140;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (141, 176, 1, 4, '2023-03-19', '322320230141');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-25', date_etude = '2023-04-05',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 141;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (142, 108, 1, 1, '2022-12-01', '322020220142');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-13' WHERE affaire_id = 142;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('108_142', 142, '2023-02-16', '2023-03-16', '19513', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 142;
UPDATE Facture SET status = 'paye', date_paiement = '2023-02-23' WHERE facture_id = '108_142';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-27', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 142;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (142, '108_142', '2023-02-28', '19513');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (143, 110, 1, 1, '2023-12-17', '322020230143');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-23', date_etude = '2024-02-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 143;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (144, 145, 1, 5, '2023-06-30', '322420230144');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-01' WHERE affaire_id = 144;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('145_144', 144, '2023-10-06', '2023-11-06', '6353', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 144;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-08' WHERE facture_id = '145_144';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-10-11' WHERE affaire_id = 144;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-16', motif_annulation = 'réalisation ratée' WHERE affaire_id = 144;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (145, 232, 1, 2, '2023-02-18', '322120230145');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-29', date_etude = '2023-04-13',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 145;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (146, 196, 1, 5, '2023-08-10', '322420230146');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-10', date_etude = '2023-09-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 146;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (147, 82, 1, 5, '2022-07-02', '322420220147');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-08', date_etude = '2022-08-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 147;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (148, 92, 1, 1, '2023-10-30', '322020230148');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-08' WHERE affaire_id = 148;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('92_148', 148, '2024-01-12', '2024-02-12', '21752', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 148;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (148, 148, NULL, 'non reussi', '2024-01-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (149, 266, 1, 4, '2023-04-10', '322320230149');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-19' WHERE affaire_id = 149;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('266_149', 149, '2023-06-29', '2023-07-29', '3960', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-07', motif_annulation = 'non paiement coté client' WHERE affaire_id = 149;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (149, 149, NULL, 'non reussi', '2023-07-07');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (150, 243, 1, 2, '2022-07-19', '322120220150');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-10' WHERE affaire_id = 150;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('243_150', 150, '2022-10-11', '2022-11-11', '8049', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-18', motif_annulation = 'non paiement coté client' WHERE affaire_id = 150;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (150, 150, NULL, 'non reussi', '2022-10-18');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (151, 266, 1, 1, '2022-07-17', '322020220151');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-11', date_etude = '2022-07-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 151;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (152, 39, 1, 3, '2022-07-28', '322220220152');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-04' WHERE affaire_id = 152;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('39_152', 152, '2022-08-07', '2022-09-07', '12942', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 152;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-09' WHERE facture_id = '39_152';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-08-10' WHERE affaire_id = 152;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-08-15' WHERE affaire_id = 152;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 152;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (153, 96, 1, 5, '2023-01-28', '322420230153');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-02', date_etude = '2023-02-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 153;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (154, 157, 1, 1, '2022-09-13', '322020220154');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-01' WHERE affaire_id = 154;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('157_154', 154, '2022-12-02', '2023-01-02', '18709', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-11', motif_annulation = 'non paiement coté client' WHERE affaire_id = 154;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (154, 154, NULL, 'non reussi', '2022-12-11');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (155, 177, 1, 1, '2022-10-10', '322020220155');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-14', date_etude = '2022-12-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 155;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (156, 155, 1, 1, '2023-01-16', '322020230156');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-04' WHERE affaire_id = 156;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('155_156', 156, '2023-04-10', '2023-05-10', '23929', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 156;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-16' WHERE facture_id = '155_156';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-21', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 156;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (156, '155_156', '2023-04-23', '23929');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (157, 56, 1, 2, '2022-03-31', '322120220157');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-07' WHERE affaire_id = 157;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('56_157', 157, '2022-04-08', '2022-05-08', '12525', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 157;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-14' WHERE facture_id = '56_157';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-19', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 157;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (157, '56_157', '2022-04-24', '12525');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (158, 23, 1, 2, '2022-05-05', '322120220158');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-07' WHERE affaire_id = 158;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('23_158', 158, '2022-06-08', '2022-07-08', '15737', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-16', motif_annulation = 'non paiement coté client' WHERE affaire_id = 158;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (158, 158, NULL, 'non reussi', '2022-06-16');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (159, 165, 1, 4, '2023-07-25', '322320230159');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-01', date_etude = '2023-09-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 159;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (160, 131, 1, 3, '2023-06-22', '322220230160');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-25' WHERE affaire_id = 160;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('131_160', 160, '2023-10-05', '2023-11-05', '5665', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 160;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-11' WHERE facture_id = '131_160';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-13', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 160;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (160, '131_160', '2023-10-17', '5665');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (161, 165, 1, 4, '2023-10-15', '322320230161');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-10' WHERE affaire_id = 161;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('165_161', 161, '2023-12-20', '2024-01-20', '18080', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-29', motif_annulation = 'non paiement coté client' WHERE affaire_id = 161;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (161, 161, NULL, 'non reussi', '2023-12-29');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (162, 257, 1, 1, '2023-06-08', '322020230162');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-09' WHERE affaire_id = 162;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('257_162', 162, '2023-07-15', '2023-08-15', '32239', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 162;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (162, 162, NULL, 'non reussi', '2023-07-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (163, 86, 1, 1, '2023-01-17', '322020230163');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-14', date_etude = '2023-02-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 163;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (164, 174, 1, 3, '2022-06-27', '322220220164');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-30', date_etude = '2022-07-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 164;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (165, 150, 1, 4, '2023-01-06', '322320230165');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-11', date_etude = '2023-01-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 165;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (166, 233, 1, 4, '2022-02-26', '322320220166');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-16', date_etude = '2022-04-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 166;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (167, 292, 1, 5, '2023-11-28', '322420230167');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-06-03', date_etude = '2024-01-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 167;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (168, 86, 1, 5, '2023-09-22', '322420230168');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-10', date_etude = '2023-11-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 168;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (169, 31, 1, 1, '2022-02-28', '322020220169');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-12', date_etude = '2022-04-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 169;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (170, 44, 1, 3, '2022-11-20', '322220220170');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-13', date_etude = '2022-12-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 170;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (171, 217, 1, 5, '2023-12-23', '322420230171');
UPDATE Affaire SET status_id = 2, date_etude = '2024-02-27' WHERE affaire_id = 171;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('217_171', 171, '2024-03-04', '2024-04-04', '15892', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 171;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (171, 171, NULL, 'non reussi', '2024-03-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (172, 198, 1, 4, '2023-07-26', '322320230172');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-26', date_etude = '2023-09-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 172;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (173, 159, 1, 3, '2023-07-08', '322220230173');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-09', date_etude = '2023-08-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 173;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (174, 278, 1, 5, '2023-09-18', '322420230174');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-22', date_etude = '2023-09-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 174;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (175, 41, 1, 3, '2022-02-15', '322220220175');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-11' WHERE affaire_id = 175;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('41_175', 175, '2022-05-21', '2022-06-21', '26743', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-29', motif_annulation = 'non paiement coté client' WHERE affaire_id = 175;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (175, 175, NULL, 'non reussi', '2022-05-29');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (176, 88, 1, 1, '2023-02-22', '322020230176');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-28' WHERE affaire_id = 176;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('88_176', 176, '2023-05-29', '2023-06-29', '14504', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-02', motif_annulation = 'non paiement coté client' WHERE affaire_id = 176;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (176, 176, NULL, 'non reussi', '2023-06-02');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (177, 199, 1, 3, '2023-12-23', '322220230177');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-26' WHERE affaire_id = 177;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('199_177', 177, '2024-01-03', '2024-02-03', '16337', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 177;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-08' WHERE facture_id = '199_177';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-11', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 177;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (177, '199_177', '2024-01-12', '16337');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (178, 234, 1, 3, '2023-07-15', '322220230178');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-17', date_etude = '2023-09-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 178;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (179, 94, 1, 3, '2023-04-21', '322220230179');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-23', date_etude = '2023-05-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 179;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (180, 111, 1, 3, '2022-04-05', '322220220180');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-30' WHERE affaire_id = 180;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('111_180', 180, '2022-07-05', '2022-08-05', '28516', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-07', motif_annulation = 'non paiement coté client' WHERE affaire_id = 180;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (180, 180, NULL, 'non reussi', '2022-07-07');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (181, 30, 1, 4, '2022-10-03', '322320220181');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-16', date_etude = '2022-11-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 181;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (182, 98, 1, 1, '2023-03-06', '322020230182');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-25' WHERE affaire_id = 182;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('98_182', 182, '2023-04-03', '2023-05-03', '21532', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-09', motif_annulation = 'non paiement coté client' WHERE affaire_id = 182;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (182, 182, NULL, 'non reussi', '2023-04-09');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (183, 173, 1, 5, '2023-10-10', '322420230183');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-07', date_etude = '2023-10-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 183;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (184, 174, 1, 2, '2022-01-28', '322120220184');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-19' WHERE affaire_id = 184;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('174_184', 184, '2022-04-22', '2022-05-22', '9895', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 184;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-24' WHERE facture_id = '174_184';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-26', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 184;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (184, '174_184', '2022-04-30', '9895');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (185, 57, 1, 2, '2022-04-01', '322120220185');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-11' WHERE affaire_id = 185;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('57_185', 185, '2022-05-20', '2022-06-20', '4700', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 185;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (185, 185, NULL, 'non reussi', '2022-05-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (186, 196, 1, 2, '2023-10-19', '322120230186');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-15' WHERE affaire_id = 186;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('196_186', 186, '2024-01-18', '2024-02-18', '17321', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-27', motif_annulation = 'non paiement coté client' WHERE affaire_id = 186;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (186, 186, NULL, 'non reussi', '2024-01-27');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (187, 294, 1, 2, '2023-06-05', '322120230187');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-09' WHERE affaire_id = 187;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('294_187', 187, '2023-08-12', '2023-09-12', '11059', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-18', motif_annulation = 'non paiement coté client' WHERE affaire_id = 187;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (187, 187, NULL, 'non reussi', '2023-08-18');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (188, 207, 1, 3, '2023-10-06', '322220230188');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-12', date_etude = '2023-12-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 188;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (189, 51, 1, 3, '2022-06-23', '322220220189');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-16' WHERE affaire_id = 189;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('51_189', 189, '2022-08-18', '2022-09-18', '14580', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-21', motif_annulation = 'non paiement coté client' WHERE affaire_id = 189;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (189, 189, NULL, 'non reussi', '2022-08-21');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (190, 144, 1, 5, '2023-04-19', '322420230190');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-15', date_etude = '2023-06-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 190;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (191, 286, 1, 5, '2023-08-09', '322420230191');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-13' WHERE affaire_id = 191;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('286_191', 191, '2023-10-14', '2023-11-14', '7034', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-18', motif_annulation = 'non paiement coté client' WHERE affaire_id = 191;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (191, 191, NULL, 'non reussi', '2023-10-18');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (192, 57, 1, 5, '2022-04-30', '322420220192');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-07', date_etude = '2022-05-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 192;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (193, 292, 1, 1, '2023-01-14', '322020230193');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-09', date_etude = '2023-01-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 193;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (194, 236, 1, 4, '2023-03-05', '322320230194');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-28' WHERE affaire_id = 194;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('236_194', 194, '2023-04-29', '2023-05-29', '22773', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 194;
UPDATE Facture SET status = 'paye', date_paiement = '2023-05-08' WHERE facture_id = '236_194';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-05-09' WHERE affaire_id = 194;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-05-11' WHERE affaire_id = 194;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 194;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (195, 244, 1, 3, '2023-12-13', '322220230195');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-29', date_etude = '2023-12-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 195;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (196, 139, 1, 1, '2023-01-23', '322020230196');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-27', date_etude = '2023-02-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 196;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (197, 73, 1, 5, '2022-12-06', '322420220197');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-20' WHERE affaire_id = 197;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('73_197', 197, '2022-12-27', '2023-01-27', '23016', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 197;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-02' WHERE facture_id = '73_197';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-01-04' WHERE affaire_id = 197;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-01-06' WHERE affaire_id = 197;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 197;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (198, 87, 1, 1, '2023-11-02', '322020230198');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-24' WHERE affaire_id = 198;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('87_198', 198, '2023-11-29', '2023-12-29', '6109', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 198;
UPDATE Facture SET status = 'paye', date_paiement = '2023-12-07' WHERE facture_id = '87_198';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-12-10' WHERE affaire_id = 198;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-14', motif_annulation = 'réalisation ratée' WHERE affaire_id = 198;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (199, 128, 1, 3, '2022-07-02', '322220220199');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-02' WHERE affaire_id = 199;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('128_199', 199, '2022-08-09', '2022-09-09', '20736', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-12', motif_annulation = 'non paiement coté client' WHERE affaire_id = 199;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (199, 199, NULL, 'non reussi', '2022-08-12');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (200, 239, 1, 4, '2023-07-22', '322320230200');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-18', date_etude = '2023-09-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 200;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (201, 30, 1, 2, '2023-01-26', '322120230201');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-17' WHERE affaire_id = 201;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('30_201', 201, '2023-02-23', '2023-03-23', '18774', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 201;
UPDATE Facture SET status = 'paye', date_paiement = '2023-02-25' WHERE facture_id = '30_201';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-01', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 201;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (201, '30_201', '2023-03-05', '18774');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (202, 53, 1, 2, '2023-09-24', '322120230202');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-16' WHERE affaire_id = 202;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('53_202', 202, '2023-10-23', '2023-11-23', '23649', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 202;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-24' WHERE facture_id = '53_202';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-10-25' WHERE affaire_id = 202;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-30', motif_annulation = 'réalisation ratée' WHERE affaire_id = 202;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (203, 217, 1, 1, '2023-01-21', '322020230203');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-21', date_etude = '2023-01-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 203;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (204, 173, 1, 1, '2022-01-31', '322020220204');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-27', date_etude = '2022-03-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 204;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (205, 127, 1, 5, '2023-03-07', '322420230205');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-11', date_etude = '2023-05-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 205;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (206, 183, 1, 2, '2023-07-12', '322120230206');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-05' WHERE affaire_id = 206;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('183_206', 206, '2023-09-11', '2023-10-11', '5241', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 206;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (206, 206, NULL, 'non reussi', '2023-09-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (207, 134, 1, 5, '2023-11-08', '322420230207');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-26' WHERE affaire_id = 207;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('134_207', 207, '2024-01-30', '2024-03-01', '30621', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 207;
UPDATE Facture SET status = 'paye', date_paiement = '2024-02-03' WHERE facture_id = '134_207';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2024-02-07' WHERE affaire_id = 207;
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-08', motif_annulation = 'réalisation ratée' WHERE affaire_id = 207;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (208, 292, 1, 4, '2023-09-25', '322320230208');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-23', date_etude = '2023-11-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 208;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (209, 120, 1, 3, '2023-09-29', '322220230209');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-15' WHERE affaire_id = 209;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('120_209', 209, '2023-12-23', '2024-01-23', '18235', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-27', motif_annulation = 'non paiement coté client' WHERE affaire_id = 209;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (209, 209, NULL, 'non reussi', '2023-12-27');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (210, 32, 1, 2, '2023-08-03', '322120230210');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-20' WHERE affaire_id = 210;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('32_210', 210, '2023-10-29', '2023-11-29', '1230', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 210;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-04' WHERE facture_id = '32_210';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-11-05' WHERE affaire_id = 210;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-08', motif_annulation = 'réalisation ratée' WHERE affaire_id = 210;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (211, 173, 1, 2, '2023-10-30', '322120230211');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-04' WHERE affaire_id = 211;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('173_211', 211, '2023-11-05', '2023-12-05', '14382', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 211;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-10' WHERE facture_id = '173_211';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-11-11' WHERE affaire_id = 211;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-16', motif_annulation = 'réalisation ratée' WHERE affaire_id = 211;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (212, 249, 1, 4, '2023-08-24', '322320230212');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-23' WHERE affaire_id = 212;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('249_212', 212, '2023-09-30', '2023-10-30', '7024', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-03', motif_annulation = 'non paiement coté client' WHERE affaire_id = 212;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (212, 212, NULL, 'non reussi', '2023-10-03');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (213, 111, 1, 5, '2022-06-10', '322420220213');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-02' WHERE affaire_id = 213;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('111_213', 213, '2022-08-12', '2022-09-12', '31967', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 213;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-17' WHERE facture_id = '111_213';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-08-20' WHERE affaire_id = 213;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-08-21' WHERE affaire_id = 213;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 213;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (214, 129, 1, 1, '2023-09-16', '322020230214');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-16', date_etude = '2023-11-05',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 214;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (215, 81, 1, 5, '2023-10-29', '322420230215');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-27' WHERE affaire_id = 215;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('81_215', 215, '2024-02-01', '2024-03-01', '24987', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 215;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (215, 215, NULL, 'non reussi', '2024-02-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (216, 250, 1, 2, '2023-05-01', '322120230216');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-03', date_etude = '2023-05-13',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 216;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (217, 58, 1, 2, '2023-12-15', '322120230217');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-18', date_etude = '2023-12-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 217;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (218, 117, 1, 1, '2023-12-25', '322020230218');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-29' WHERE affaire_id = 218;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('117_218', 218, '2024-01-06', '2024-02-06', '7825', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-09', motif_annulation = 'non paiement coté client' WHERE affaire_id = 218;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (218, 218, NULL, 'non reussi', '2024-01-09');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (219, 45, 1, 1, '2022-11-12', '322020220219');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-08', date_etude = '2022-11-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 219;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (220, 147, 1, 2, '2022-01-22', '322120220220');
UPDATE Affaire SET status_id = 2, date_etude = '2022-02-01' WHERE affaire_id = 220;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('147_220', 220, '2022-02-07', '2022-03-07', '10559', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-02-11', motif_annulation = 'non paiement coté client' WHERE affaire_id = 220;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (220, 220, NULL, 'non reussi', '2022-02-11');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (221, 170, 1, 5, '2022-01-10', '322420220221');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-25', date_etude = '2022-02-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 221;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (222, 93, 1, 5, '2023-11-03', '322420230222');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-16' WHERE affaire_id = 222;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('93_222', 222, '2023-12-23', '2024-01-23', '6461', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-30', motif_annulation = 'non paiement coté client' WHERE affaire_id = 222;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (222, 222, NULL, 'non reussi', '2023-12-30');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (223, 163, 1, 4, '2022-04-27', '322320220223');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-16' WHERE affaire_id = 223;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('163_223', 223, '2022-05-21', '2022-06-21', '6323', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-26', motif_annulation = 'non paiement coté client' WHERE affaire_id = 223;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (223, 223, NULL, 'non reussi', '2022-05-26');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (224, 230, 1, 4, '2023-10-07', '322320230224');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-16', date_etude = '2023-11-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 224;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (225, 125, 1, 2, '2023-04-14', '322120230225');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-22' WHERE affaire_id = 225;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('125_225', 225, '2023-06-25', '2023-07-25', '10745', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 225;
UPDATE Facture SET status = 'paye', date_paiement = '2023-06-28' WHERE facture_id = '125_225';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-06-29' WHERE affaire_id = 225;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-07-02' WHERE affaire_id = 225;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 225;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (226, 84, 1, 1, '2022-06-11', '322020220226');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-07', date_etude = '2022-07-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 226;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (227, 33, 1, 5, '2022-02-13', '322420220227');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-10', date_etude = '2022-02-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 227;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (228, 185, 1, 5, '2023-08-23', '322420230228');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-27' WHERE affaire_id = 228;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('185_228', 228, '2023-09-30', '2023-10-30', '19243', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 228;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-04' WHERE facture_id = '185_228';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-05', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 228;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (228, '185_228', '2023-10-09', '19243');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (229, 279, 1, 1, '2022-02-13', '322020220229');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-02' WHERE affaire_id = 229;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('279_229', 229, '2022-05-08', '2022-06-08', '16132', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 229;
UPDATE Facture SET status = 'paye', date_paiement = '2022-05-18' WHERE facture_id = '279_229';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-05-23' WHERE affaire_id = 229;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-05-26' WHERE affaire_id = 229;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 229;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (230, 7, 1, 3, '2022-12-28', '322220220230');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-15' WHERE affaire_id = 230;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('7_230', 230, '2023-02-20', '2023-03-20', '14267', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 230;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-01' WHERE facture_id = '7_230';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-03-06' WHERE affaire_id = 230;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-11', motif_annulation = 'réalisation ratée' WHERE affaire_id = 230;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (231, 279, 1, 3, '2022-06-13', '322220220231');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-24' WHERE affaire_id = 231;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('279_231', 231, '2022-06-28', '2022-07-28', '27029', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 231;
UPDATE Facture SET status = 'paye', date_paiement = '2022-07-04' WHERE facture_id = '279_231';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-07-07' WHERE affaire_id = 231;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-12', motif_annulation = 'réalisation ratée' WHERE affaire_id = 231;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (232, 248, 1, 1, '2023-02-10', '322020230232');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-04' WHERE affaire_id = 232;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('248_232', 232, '2023-05-07', '2023-06-07', '20478', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 232;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (232, 232, NULL, 'non reussi', '2023-05-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (233, 46, 1, 4, '2023-11-16', '322320230233');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-27' WHERE affaire_id = 233;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('46_233', 233, '2024-02-01', '2024-03-01', '22893', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 233;
UPDATE Facture SET status = 'paye', date_paiement = '2024-02-06' WHERE facture_id = '46_233';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-07', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 233;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (233, '46_233', '2024-02-11', '22893');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (234, 237, 1, 3, '2023-08-26', '322220230234');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-03' WHERE affaire_id = 234;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('237_234', 234, '2023-09-08', '2023-10-08', '29296', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-12', motif_annulation = 'non paiement coté client' WHERE affaire_id = 234;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (234, 234, NULL, 'non reussi', '2023-09-12');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (235, 19, 1, 3, '2023-02-20', '322220230235');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-18', date_etude = '2023-02-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 235;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (236, 100, 1, 1, '2022-10-03', '322020220236');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-25', date_etude = '2022-10-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 236;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (237, 189, 1, 4, '2023-05-24', '322320230237');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-18' WHERE affaire_id = 237;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('189_237', 237, '2023-06-24', '2023-07-24', '12052', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-28', motif_annulation = 'non paiement coté client' WHERE affaire_id = 237;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (237, 237, NULL, 'non reussi', '2023-06-28');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (238, 278, 1, 5, '2023-03-01', '322420230238');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-31', date_etude = '2023-03-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 238;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (239, 1, 1, 3, '2022-10-02', '322220220239');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-15' WHERE affaire_id = 239;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('1_239', 239, '2022-10-16', '2022-11-16', '14914', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 239;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (239, 239, NULL, 'non reussi', '2022-10-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (240, 236, 1, 3, '2022-07-28', '322220220240');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-27', date_etude = '2022-09-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 240;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (241, 222, 1, 4, '2023-02-12', '322320230241');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-11' WHERE affaire_id = 241;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('222_241', 241, '2023-03-17', '2023-04-17', '31537', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-26', motif_annulation = 'non paiement coté client' WHERE affaire_id = 241;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (241, 241, NULL, 'non reussi', '2023-03-26');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (242, 134, 1, 3, '2023-08-26', '322220230242');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-13', date_etude = '2023-10-14',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 242;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (243, 239, 1, 5, '2022-02-02', '322420220243');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-15', date_etude = '2022-02-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 243;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (244, 165, 1, 3, '2023-06-10', '322220230244');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-21', date_etude = '2023-08-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 244;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (245, 116, 1, 3, '2022-12-31', '322220220245');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-10' WHERE affaire_id = 245;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('116_245', 245, '2023-02-16', '2023-03-16', '29044', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 245;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (245, 245, NULL, 'non reussi', '2023-02-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (246, 96, 1, 1, '2023-12-19', '322020230246');
UPDATE Affaire SET status_id = 2, date_etude = '2024-02-27' WHERE affaire_id = 246;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('96_246', 246, '2024-03-04', '2024-04-04', '14078', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 246;
UPDATE Facture SET status = 'paye', date_paiement = '2024-03-07' WHERE facture_id = '96_246';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-09', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 246;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (246, '96_246', '2024-03-10', '14078');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (247, 49, 1, 1, '2022-02-28', '322020220247');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-05' WHERE affaire_id = 247;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('49_247', 247, '2022-06-15', '2022-07-15', '36', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-22', motif_annulation = 'non paiement coté client' WHERE affaire_id = 247;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (247, 247, NULL, 'non reussi', '2022-06-22');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (248, 297, 1, 1, '2022-11-23', '322020220248');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-14', date_etude = '2022-12-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 248;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (249, 37, 1, 1, '2022-04-03', '322020220249');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-28', date_etude = '2022-05-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 249;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (250, 7, 1, 5, '2023-07-10', '322420230250');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-29' WHERE affaire_id = 250;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('7_250', 250, '2023-10-02', '2023-11-02', '31273', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 250;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-08' WHERE facture_id = '7_250';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-10-13' WHERE affaire_id = 250;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-16', motif_annulation = 'réalisation ratée' WHERE affaire_id = 250;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (251, 273, 1, 3, '2023-05-29', '322220230251');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-23', date_etude = '2023-06-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 251;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (252, 193, 1, 5, '2022-01-06', '322420220252');
UPDATE Affaire SET status_id = 2, date_etude = '2022-02-16' WHERE affaire_id = 252;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('193_252', 252, '2022-02-17', '2022-03-17', '20954', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-02-23', motif_annulation = 'non paiement coté client' WHERE affaire_id = 252;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (252, 252, NULL, 'non reussi', '2022-02-23');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (253, 163, 1, 2, '2023-12-14', '322120230253');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-19', date_etude = '2024-01-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 253;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (254, 100, 1, 2, '2022-03-23', '322120220254');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-12', date_etude = '2022-04-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 254;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (255, 133, 1, 4, '2023-10-15', '322320230255');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-25' WHERE affaire_id = 255;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('133_255', 255, '2023-12-04', '2024-01-04', '31406', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-12', motif_annulation = 'non paiement coté client' WHERE affaire_id = 255;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (255, 255, NULL, 'non reussi', '2023-12-12');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (256, 240, 1, 2, '2022-05-06', '322120220256');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-10', date_etude = '2022-06-13',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 256;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (257, 40, 1, 5, '2022-03-23', '322420220257');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-12', date_etude = '2022-04-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 257;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (258, 86, 1, 5, '2023-09-24', '322420230258');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-23', date_etude = '2023-10-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 258;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (259, 58, 1, 5, '2023-05-18', '322420230259');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-01', date_etude = '2023-07-05',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 259;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (260, 187, 1, 2, '2022-01-30', '322120220260');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-04', date_etude = '2022-03-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 260;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (261, 71, 1, 3, '2023-09-22', '322220230261');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-25', date_etude = '2023-11-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 261;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (262, 67, 1, 3, '2023-02-01', '322220230262');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-20' WHERE affaire_id = 262;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('67_262', 262, '2023-03-27', '2023-04-27', '8427', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 262;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-30' WHERE facture_id = '67_262';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-04', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 262;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (262, '67_262', '2023-04-07', '8427');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (263, 22, 1, 3, '2022-11-19', '322220220263');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-19' WHERE affaire_id = 263;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('22_263', 263, '2023-01-22', '2023-02-22', '14876', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 263;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-30' WHERE facture_id = '22_263';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-04', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 263;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (263, '22_263', '2023-02-09', '14876');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (264, 227, 1, 5, '2023-01-05', '322420230264');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-07' WHERE affaire_id = 264;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('227_264', 264, '2023-02-15', '2023-03-15', '19219', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 264;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (264, 264, NULL, 'non reussi', '2023-02-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (265, 186, 1, 3, '2022-11-13', '322220220265');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-29' WHERE affaire_id = 265;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('186_265', 265, '2023-02-04', '2023-03-04', '3064', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-08', motif_annulation = 'non paiement coté client' WHERE affaire_id = 265;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (265, 265, NULL, 'non reussi', '2023-02-08');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (266, 114, 1, 1, '2022-12-16', '322020220266');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-17' WHERE affaire_id = 266;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('114_266', 266, '2023-03-26', '2023-04-26', '9910', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 266;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-29' WHERE facture_id = '114_266';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-03-31' WHERE affaire_id = 266;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-04-05' WHERE affaire_id = 266;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 266;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (267, 265, 1, 1, '2023-09-18', '322020230267');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-23', date_etude = '2023-10-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 267;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (268, 8, 1, 2, '2022-04-06', '322120220268');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-12' WHERE affaire_id = 268;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('8_268', 268, '2022-07-17', '2022-08-17', '9550', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 268;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (268, 268, NULL, 'non reussi', '2022-07-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (269, 263, 1, 3, '2023-01-05', '322220230269');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-25', date_etude = '2023-03-03',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 269;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (270, 210, 1, 3, '2022-08-28', '322220220270');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-14', date_etude = '2022-10-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 270;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (271, 192, 1, 4, '2022-09-19', '322320220271');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-28', date_etude = '2022-11-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 271;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (272, 252, 1, 5, '2022-07-17', '322420220272');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-15' WHERE affaire_id = 272;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('252_272', 272, '2022-10-16', '2022-11-16', '23697', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-22', motif_annulation = 'non paiement coté client' WHERE affaire_id = 272;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (272, 272, NULL, 'non reussi', '2022-10-22');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (273, 271, 1, 1, '2023-05-27', '322020230273');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-07' WHERE affaire_id = 273;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('271_273', 273, '2023-07-17', '2023-08-17', '20406', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-21', motif_annulation = 'non paiement coté client' WHERE affaire_id = 273;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (273, 273, NULL, 'non reussi', '2023-07-21');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (274, 264, 1, 2, '2023-08-17', '322120230274');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-11' WHERE affaire_id = 274;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('264_274', 274, '2023-11-12', '2023-12-12', '5467', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 274;
UPDATE Facture SET status = 'paye', date_paiement = '2023-11-22' WHERE facture_id = '264_274';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-11-24' WHERE affaire_id = 274;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-11-26' WHERE affaire_id = 274;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 274;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (275, 17, 1, 3, '2023-11-08', '322220230275');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-23', date_etude = '2023-12-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 275;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (276, 212, 1, 2, '2023-04-27', '322120230276');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-24' WHERE affaire_id = 276;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('212_276', 276, '2023-07-01', '2023-08-01', '22804', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-08', motif_annulation = 'non paiement coté client' WHERE affaire_id = 276;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (276, 276, NULL, 'non reussi', '2023-07-08');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (277, 45, 1, 4, '2023-01-25', '322320230277');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-24', date_etude = '2023-02-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 277;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (278, 176, 1, 1, '2023-02-04', '322020230278');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-07', date_etude = '2023-02-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 278;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (279, 268, 1, 3, '2023-06-30', '322220230279');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-05', date_etude = '2023-08-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 279;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (280, 292, 1, 1, '2022-04-22', '322020220280');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-13' WHERE affaire_id = 280;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('292_280', 280, '2022-07-18', '2022-08-18', '31731', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 280;
UPDATE Facture SET status = 'paye', date_paiement = '2022-07-25' WHERE facture_id = '292_280';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-07-30' WHERE affaire_id = 280;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-03', motif_annulation = 'réalisation ratée' WHERE affaire_id = 280;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (281, 84, 1, 1, '2023-08-28', '322020230281');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-10' WHERE affaire_id = 281;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('84_281', 281, '2023-09-12', '2023-10-12', '23456', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 281;
UPDATE Facture SET status = 'paye', date_paiement = '2023-09-18' WHERE facture_id = '84_281';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-09-19' WHERE affaire_id = 281;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-09-21' WHERE affaire_id = 281;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 281;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (282, 289, 1, 3, '2022-04-08', '322220220282');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-07' WHERE affaire_id = 282;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('289_282', 282, '2022-07-10', '2022-08-10', '794', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 282;
UPDATE Facture SET status = 'paye', date_paiement = '2022-07-13' WHERE facture_id = '289_282';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-14', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 282;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (282, '289_282', '2022-07-16', '794');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (283, 95, 1, 3, '2022-10-03', '322220220283');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-06' WHERE affaire_id = 283;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('95_283', 283, '2022-12-13', '2023-01-13', '2307', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-21', motif_annulation = 'non paiement coté client' WHERE affaire_id = 283;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (283, 283, NULL, 'non reussi', '2022-12-21');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (284, 110, 1, 5, '2023-12-16', '322420230284');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-29', date_etude = '2024-01-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 284;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (285, 194, 1, 1, '2022-09-03', '322020220285');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-13', date_etude = '2022-09-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 285;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (286, 274, 1, 4, '2023-03-24', '322320230286');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-05' WHERE affaire_id = 286;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('274_286', 286, '2023-05-14', '2023-06-14', '12834', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-18', motif_annulation = 'non paiement coté client' WHERE affaire_id = 286;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (286, 286, NULL, 'non reussi', '2023-05-18');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (287, 149, 1, 5, '2023-04-05', '322420230287');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-21' WHERE affaire_id = 287;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('149_287', 287, '2023-06-29', '2023-07-29', '24488', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 287;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-03' WHERE facture_id = '149_287';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-07', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 287;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (287, '149_287', '2023-07-09', '24488');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (288, 286, 1, 3, '2022-11-27', '322220220288');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-17', date_etude = '2022-12-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 288;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (289, 185, 1, 1, '2023-11-19', '322020230289');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-22' WHERE affaire_id = 289;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('185_289', 289, '2023-12-01', '2024-01-01', '31321', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-03', motif_annulation = 'non paiement coté client' WHERE affaire_id = 289;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (289, 289, NULL, 'non reussi', '2023-12-03');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (290, 291, 1, 2, '2023-04-13', '322120230290');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-07' WHERE affaire_id = 290;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('291_290', 290, '2023-07-12', '2023-08-12', '22701', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 290;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-18' WHERE facture_id = '291_290';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-07-20' WHERE affaire_id = 290;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-23', motif_annulation = 'réalisation ratée' WHERE affaire_id = 290;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (291, 193, 1, 4, '2022-07-10', '322320220291');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-20', date_etude = '2022-08-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 291;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (292, 192, 1, 5, '2022-03-13', '322420220292');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-14' WHERE affaire_id = 292;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('192_292', 292, '2022-05-23', '2022-06-23', '6122', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 292;
UPDATE Facture SET status = 'paye', date_paiement = '2022-05-26' WHERE facture_id = '192_292';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-27', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 292;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (292, '192_292', '2022-05-30', '6122');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (293, 162, 1, 1, '2022-08-17', '322020220293');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-02' WHERE affaire_id = 293;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('162_293', 293, '2022-10-11', '2022-11-11', '7772', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-15', motif_annulation = 'non paiement coté client' WHERE affaire_id = 293;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (293, 293, NULL, 'non reussi', '2022-10-15');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (294, 90, 1, 4, '2022-02-09', '322320220294');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-13' WHERE affaire_id = 294;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('90_294', 294, '2022-04-14', '2022-05-14', '4057', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 294;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-19' WHERE facture_id = '90_294';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-21', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 294;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (294, '90_294', '2022-04-25', '4057');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (295, 14, 1, 4, '2023-11-03', '322320230295');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-17', date_etude = '2023-12-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 295;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (296, 263, 1, 1, '2022-01-15', '322020220296');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-07', date_etude = '2022-03-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 296;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (297, 29, 1, 2, '2023-08-12', '322120230297');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-16' WHERE affaire_id = 297;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('29_297', 297, '2023-09-25', '2023-10-25', '6445', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-02', motif_annulation = 'non paiement coté client' WHERE affaire_id = 297;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (297, 297, NULL, 'non reussi', '2023-10-02');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (298, 290, 1, 5, '2022-03-15', '322420220298');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-30' WHERE affaire_id = 298;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('290_298', 298, '2022-06-06', '2022-07-06', '5404', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 298;
UPDATE Facture SET status = 'paye', date_paiement = '2022-06-15' WHERE facture_id = '290_298';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-06-16' WHERE affaire_id = 298;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-06-20' WHERE affaire_id = 298;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 298;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (299, 44, 1, 3, '2022-05-21', '322220220299');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-23', date_etude = '2022-06-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 299;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (300, 28, 1, 3, '2023-12-10', '322220230300');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-30', date_etude = '2024-01-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 300;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (301, 24, 1, 2, '2022-08-01', '322120220301');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-03' WHERE affaire_id = 301;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('24_301', 301, '2022-10-08', '2022-11-08', '17934', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-14', motif_annulation = 'non paiement coté client' WHERE affaire_id = 301;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (301, 301, NULL, 'non reussi', '2022-10-14');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (302, 42, 1, 5, '2023-07-11', '322420230302');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-29', date_etude = '2023-08-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 302;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (303, 47, 1, 4, '2022-02-02', '322320220303');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-14' WHERE affaire_id = 303;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('47_303', 303, '2022-03-17', '2022-04-17', '20228', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 303;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (303, 303, NULL, 'non reussi', '2022-03-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (304, 204, 1, 1, '2023-09-26', '322020230304');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-14' WHERE affaire_id = 304;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('204_304', 304, '2023-10-22', '2023-11-22', '12558', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-01', motif_annulation = 'non paiement coté client' WHERE affaire_id = 304;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (304, 304, NULL, 'non reussi', '2023-11-01');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (305, 85, 1, 3, '2022-12-16', '322220220305');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-11' WHERE affaire_id = 305;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('85_305', 305, '2023-02-21', '2023-03-21', '5253', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 305;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-01' WHERE facture_id = '85_305';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-03-02' WHERE affaire_id = 305;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-06', motif_annulation = 'réalisation ratée' WHERE affaire_id = 305;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (306, 79, 1, 2, '2022-07-28', '322120220306');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-03', date_etude = '2022-09-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 306;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (307, 71, 1, 4, '2023-11-28', '322320230307');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-15' WHERE affaire_id = 307;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('71_307', 307, '2023-12-23', '2024-01-23', '12016', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 307;
UPDATE Facture SET status = 'paye', date_paiement = '2023-12-28' WHERE facture_id = '71_307';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-01', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 307;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (307, '71_307', '2024-01-05', '12016');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (308, 260, 1, 2, '2022-05-10', '322120220308');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-15', date_etude = '2022-06-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 308;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (309, 113, 1, 1, '2022-10-31', '322020220309');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-06' WHERE affaire_id = 309;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('113_309', 309, '2023-01-10', '2023-02-10', '7847', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-13', motif_annulation = 'non paiement coté client' WHERE affaire_id = 309;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (309, 309, NULL, 'non reussi', '2023-01-13');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (310, 35, 1, 3, '2023-01-13', '322220230310');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-02' WHERE affaire_id = 310;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('35_310', 310, '2023-04-04', '2023-05-04', '14922', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 310;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-12' WHERE facture_id = '35_310';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-13', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 310;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (310, '35_310', '2023-04-16', '14922');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (311, 209, 1, 2, '2023-11-03', '322120230311');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-06-13', date_etude = '2023-12-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 311;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (312, 159, 1, 4, '2023-07-05', '322320230312');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-26' WHERE affaire_id = 312;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('159_312', 312, '2023-08-03', '2023-09-03', '20084', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 312;
UPDATE Facture SET status = 'paye', date_paiement = '2023-08-12' WHERE facture_id = '159_312';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-08-14' WHERE affaire_id = 312;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-16', motif_annulation = 'réalisation ratée' WHERE affaire_id = 312;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (313, 138, 1, 3, '2022-11-17', '322220220313');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-28' WHERE affaire_id = 313;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('138_313', 313, '2022-12-03', '2023-01-03', '9679', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-05', motif_annulation = 'non paiement coté client' WHERE affaire_id = 313;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (313, 313, NULL, 'non reussi', '2022-12-05');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (314, 293, 1, 4, '2023-08-18', '322320230314');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-07', date_etude = '2023-09-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 314;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (315, 209, 1, 5, '2022-11-14', '322420220315');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-04', date_etude = '2023-01-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 315;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (316, 218, 1, 3, '2022-04-10', '322220220316');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-31', date_etude = '2022-05-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 316;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (317, 150, 1, 1, '2022-06-26', '322020220317');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-01', date_etude = '2022-07-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 317;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (318, 69, 1, 2, '2023-04-06', '322120230318');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-11', date_etude = '2023-04-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 318;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (319, 150, 1, 1, '2023-06-02', '322020230319');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-12' WHERE affaire_id = 319;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('150_319', 319, '2023-08-18', '2023-09-18', '3899', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 319;
UPDATE Facture SET status = 'paye', date_paiement = '2023-08-25' WHERE facture_id = '150_319';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-26', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 319;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (319, '150_319', '2023-08-30', '3899');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (320, 111, 1, 5, '2022-11-13', '322420220320');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-25' WHERE affaire_id = 320;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('111_320', 320, '2022-12-28', '2023-01-28', '17723', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-06', motif_annulation = 'non paiement coté client' WHERE affaire_id = 320;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (320, 320, NULL, 'non reussi', '2023-01-06');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (321, 265, 1, 3, '2022-06-29', '322220220321');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-09', date_etude = '2022-07-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 321;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (322, 142, 1, 3, '2023-08-27', '322220230322');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-17' WHERE affaire_id = 322;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('142_322', 322, '2023-10-25', '2023-11-25', '161', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 322;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-31' WHERE facture_id = '142_322';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-11-02' WHERE affaire_id = 322;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-04', motif_annulation = 'réalisation ratée' WHERE affaire_id = 322;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (323, 70, 1, 5, '2022-05-21', '322420220323');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-15' WHERE affaire_id = 323;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('70_323', 323, '2022-06-25', '2022-07-25', '24695', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 323;
UPDATE Facture SET status = 'paye', date_paiement = '2022-06-30' WHERE facture_id = '70_323';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-01', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 323;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (323, '70_323', '2022-07-06', '24695');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (324, 280, 1, 2, '2022-11-12', '322120220324');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-12', date_etude = '2022-11-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 324;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (325, 17, 1, 1, '2022-05-12', '322020220325');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-22' WHERE affaire_id = 325;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('17_325', 325, '2022-05-30', '2022-06-30', '29191', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-08', motif_annulation = 'non paiement coté client' WHERE affaire_id = 325;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (325, 325, NULL, 'non reussi', '2022-06-08');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (326, 206, 1, 3, '2023-03-02', '322220230326');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-06', date_etude = '2023-04-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 326;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (327, 121, 1, 2, '2022-11-24', '322120220327');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-13', date_etude = '2022-12-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 327;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (328, 166, 1, 5, '2022-05-06', '322420220328');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-31', date_etude = '2022-05-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 328;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (329, 132, 1, 2, '2023-02-11', '322120230329');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-31', date_etude = '2023-03-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 329;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (330, 59, 1, 1, '2023-12-24', '322020230330');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-28', date_etude = '2024-02-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 330;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (331, 270, 1, 1, '2022-12-21', '322020220331');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-29' WHERE affaire_id = 331;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('270_331', 331, '2023-01-07', '2023-02-07', '10471', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 331;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (331, 331, NULL, 'non reussi', '2023-01-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (332, 53, 1, 1, '2023-11-18', '322020230332');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-26' WHERE affaire_id = 332;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('53_332', 332, '2023-12-29', '2024-01-29', '4232', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-08', motif_annulation = 'non paiement coté client' WHERE affaire_id = 332;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (332, 332, NULL, 'non reussi', '2024-01-08');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (333, 232, 1, 1, '2022-11-06', '322020220333');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-01' WHERE affaire_id = 333;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('232_333', 333, '2022-12-08', '2023-01-08', '14216', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 333;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-17' WHERE facture_id = '232_333';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-21', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 333;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (333, '232_333', '2022-12-22', '14216');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (334, 79, 1, 3, '2022-05-29', '322220220334');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-23' WHERE affaire_id = 334;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('79_334', 334, '2022-07-31', '2022-08-31', '14691', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-07', motif_annulation = 'non paiement coté client' WHERE affaire_id = 334;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (334, 334, NULL, 'non reussi', '2022-08-07');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (335, 200, 1, 1, '2022-03-17', '322020220335');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-16', date_etude = '2022-04-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 335;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (336, 6, 1, 5, '2023-12-15', '322420230336');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-26' WHERE affaire_id = 336;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('6_336', 336, '2024-01-03', '2024-02-03', '12200', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-07', motif_annulation = 'non paiement coté client' WHERE affaire_id = 336;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (336, 336, NULL, 'non reussi', '2024-01-07');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (337, 133, 1, 3, '2023-09-25', '322220230337');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-23' WHERE affaire_id = 337;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('133_337', 337, '2023-11-28', '2023-12-28', '14787', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-04', motif_annulation = 'non paiement coté client' WHERE affaire_id = 337;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (337, 337, NULL, 'non reussi', '2023-12-04');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (338, 186, 1, 2, '2023-06-23', '322120230338');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-29', date_etude = '2023-07-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 338;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (339, 277, 1, 4, '2023-08-09', '322320230339');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-26' WHERE affaire_id = 339;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('277_339', 339, '2023-10-04', '2023-11-04', '25395', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 339;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-07' WHERE facture_id = '277_339';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-12', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 339;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (339, '277_339', '2023-10-14', '25395');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (340, 52, 1, 5, '2022-03-15', '322420220340');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-06', date_etude = '2022-05-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 340;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (341, 264, 1, 3, '2022-07-21', '322220220341');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-17', date_etude = '2022-09-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 341;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (342, 49, 1, 1, '2022-05-29', '322020220342');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-24', date_etude = '2022-06-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 342;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (343, 137, 1, 3, '2023-02-18', '322220230343');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-03' WHERE affaire_id = 343;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('137_343', 343, '2023-03-06', '2023-04-06', '13681', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-13', motif_annulation = 'non paiement coté client' WHERE affaire_id = 343;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (343, 343, NULL, 'non reussi', '2023-03-13');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (344, 228, 1, 5, '2022-04-13', '322420220344');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-31' WHERE affaire_id = 344;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('228_344', 344, '2022-06-07', '2022-07-07', '12988', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 344;
UPDATE Facture SET status = 'paye', date_paiement = '2022-06-14' WHERE facture_id = '228_344';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-06-15' WHERE affaire_id = 344;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-06-17' WHERE affaire_id = 344;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 344;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (345, 13, 1, 2, '2022-10-02', '322120220345');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-23', date_etude = '2022-11-27',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 345;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (346, 153, 1, 5, '2022-09-28', '322420220346');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-26', date_etude = '2022-10-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 346;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (347, 206, 1, 4, '2022-09-16', '322320220347');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-16' WHERE affaire_id = 347;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('206_347', 347, '2022-10-20', '2022-11-20', '22116', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-21', motif_annulation = 'non paiement coté client' WHERE affaire_id = 347;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (347, 347, NULL, 'non reussi', '2022-10-21');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (348, 137, 1, 1, '2023-09-25', '322020230348');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-15' WHERE affaire_id = 348;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('137_348', 348, '2023-11-17', '2023-12-17', '6623', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 348;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (348, 348, NULL, 'non reussi', '2023-11-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (349, 79, 1, 3, '2022-05-19', '322220220349');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-26' WHERE affaire_id = 349;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('79_349', 349, '2022-06-03', '2022-07-03', '7035', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-04', motif_annulation = 'non paiement coté client' WHERE affaire_id = 349;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (349, 349, NULL, 'non reussi', '2022-06-04');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (350, 285, 1, 5, '2022-03-06', '322420220350');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-05', date_etude = '2022-05-05',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 350;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (351, 95, 1, 2, '2023-06-02', '322120230351');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-28' WHERE affaire_id = 351;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('95_351', 351, '2023-08-04', '2023-09-04', '5127', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 351;
UPDATE Facture SET status = 'paye', date_paiement = '2023-08-11' WHERE facture_id = '95_351';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-08-12' WHERE affaire_id = 351;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-17', motif_annulation = 'réalisation ratée' WHERE affaire_id = 351;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (352, 218, 1, 3, '2023-05-24', '322220230352');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-13' WHERE affaire_id = 352;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('218_352', 352, '2023-07-17', '2023-08-17', '24410', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 352;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-22' WHERE facture_id = '218_352';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-07-25' WHERE affaire_id = 352;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-26', motif_annulation = 'réalisation ratée' WHERE affaire_id = 352;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (353, 88, 1, 4, '2022-11-27', '322320220353');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-11' WHERE affaire_id = 353;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('88_353', 353, '2022-12-18', '2023-01-18', '5780', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 353;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-28' WHERE facture_id = '88_353';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-02', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 353;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (353, '88_353', '2023-01-04', '5780');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (354, 214, 1, 3, '2022-09-13', '322220220354');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-05', date_etude = '2022-10-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 354;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (355, 268, 1, 5, '2022-03-20', '322420220355');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-19', date_etude = '2022-04-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 355;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (356, 264, 1, 5, '2023-03-01', '322420230356');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-25' WHERE affaire_id = 356;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('264_356', 356, '2023-06-04', '2023-07-04', '18307', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 356;
UPDATE Facture SET status = 'paye', date_paiement = '2023-06-07' WHERE facture_id = '264_356';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-10', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 356;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (356, '264_356', '2023-06-14', '18307');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (357, 234, 1, 4, '2023-09-13', '322320230357');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-25' WHERE affaire_id = 357;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('234_357', 357, '2023-10-02', '2023-11-02', '7517', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 357;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-07' WHERE facture_id = '234_357';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-11', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 357;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (357, '234_357', '2023-10-12', '7517');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (358, 212, 1, 4, '2022-12-09', '322320220358');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-24' WHERE affaire_id = 358;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('212_358', 358, '2023-01-26', '2023-02-26', '18582', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-04', motif_annulation = 'non paiement coté client' WHERE affaire_id = 358;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (358, 358, NULL, 'non reussi', '2023-02-04');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (359, 220, 1, 5, '2023-05-23', '322420230359');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-17', date_etude = '2023-07-14',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 359;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (360, 223, 1, 3, '2022-02-14', '322220220360');
UPDATE Affaire SET status_id = 2, date_etude = '2022-02-23' WHERE affaire_id = 360;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('223_360', 360, '2022-02-24', '2022-03-24', '16169', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-01', motif_annulation = 'non paiement coté client' WHERE affaire_id = 360;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (360, 360, NULL, 'non reussi', '2022-03-01');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (361, 256, 1, 2, '2022-01-12', '322120220361');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-12', date_etude = '2022-03-03',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 361;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (362, 21, 1, 3, '2023-11-30', '322220230362');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-09' WHERE affaire_id = 362;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('21_362', 362, '2023-12-14', '2024-01-14', '25338', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-23', motif_annulation = 'non paiement coté client' WHERE affaire_id = 362;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (362, 362, NULL, 'non reussi', '2023-12-23');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (363, 299, 1, 4, '2023-12-30', '322320230363');
UPDATE Affaire SET status_id = 2, date_etude = '2024-03-08' WHERE affaire_id = 363;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('299_363', 363, '2024-03-09', '2024-04-09', '23166', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-13', motif_annulation = 'non paiement coté client' WHERE affaire_id = 363;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (363, 363, NULL, 'non reussi', '2024-03-13');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (364, 186, 1, 3, '2022-02-28', '322220220364');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-11' WHERE affaire_id = 364;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('186_364', 364, '2022-03-18', '2022-04-18', '30174', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-22', motif_annulation = 'non paiement coté client' WHERE affaire_id = 364;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (364, 364, NULL, 'non reussi', '2022-03-22');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (365, 272, 1, 1, '2023-03-01', '322020230365');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-30' WHERE affaire_id = 365;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('272_365', 365, '2023-04-09', '2023-05-09', '8730', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 365;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-18' WHERE facture_id = '272_365';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-04-23' WHERE affaire_id = 365;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-24', motif_annulation = 'réalisation ratée' WHERE affaire_id = 365;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (366, 98, 1, 1, '2022-01-25', '322020220366');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-27' WHERE affaire_id = 366;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('98_366', 366, '2022-04-01', '2022-05-01', '11412', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 366;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-05' WHERE facture_id = '98_366';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-04-06' WHERE affaire_id = 366;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-08', motif_annulation = 'réalisation ratée' WHERE affaire_id = 366;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (367, 269, 1, 1, '2022-10-07', '322020220367');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-01', date_etude = '2022-10-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 367;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (368, 139, 1, 2, '2022-09-02', '322120220368');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-30' WHERE affaire_id = 368;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('139_368', 368, '2022-11-04', '2022-12-04', '293', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-08', motif_annulation = 'non paiement coté client' WHERE affaire_id = 368;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (368, 368, NULL, 'non reussi', '2022-11-08');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (369, 186, 1, 2, '2022-09-19', '322120220369');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-25', date_etude = '2022-10-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 369;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (370, 162, 1, 2, '2022-03-22', '322120220370');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-09' WHERE affaire_id = 370;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('162_370', 370, '2022-05-15', '2022-06-15', '25199', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 370;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (370, 370, NULL, 'non reussi', '2022-05-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (371, 106, 1, 1, '2023-08-11', '322020230371');
UPDATE Affaire SET status_id = 2, date_etude = '2023-11-04' WHERE affaire_id = 371;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('106_371', 371, '2023-11-09', '2023-12-09', '8791', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 371;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (371, 371, NULL, 'non reussi', '2023-11-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (372, 202, 1, 2, '2022-07-08', '322120220372');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-17' WHERE affaire_id = 372;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('202_372', 372, '2022-08-22', '2022-09-22', '21121', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-29', motif_annulation = 'non paiement coté client' WHERE affaire_id = 372;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (372, 372, NULL, 'non reussi', '2022-08-29');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (373, 154, 1, 4, '2023-03-06', '322320230373');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-27', date_etude = '2023-03-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 373;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (374, 14, 1, 3, '2023-06-16', '322220230374');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-09', date_etude = '2023-07-05',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 374;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (375, 216, 1, 4, '2022-07-03', '322320220375');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-28', date_etude = '2022-07-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 375;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (376, 298, 1, 4, '2023-03-31', '322320230376');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-03', date_etude = '2023-05-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 376;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (377, 223, 1, 4, '2022-12-31', '322320220377');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-30' WHERE affaire_id = 377;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('223_377', 377, '2023-04-05', '2023-05-05', '13128', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-12', motif_annulation = 'non paiement coté client' WHERE affaire_id = 377;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (377, 377, NULL, 'non reussi', '2023-04-12');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (378, 78, 1, 5, '2022-03-21', '322420220378');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-02' WHERE affaire_id = 378;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('78_378', 378, '2022-06-09', '2022-07-09', '22807', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 378;
UPDATE Facture SET status = 'paye', date_paiement = '2022-06-18' WHERE facture_id = '78_378';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-22', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 378;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (378, '78_378', '2022-06-25', '22807');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (379, 295, 1, 1, '2022-11-18', '322020220379');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-07', date_etude = '2022-12-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 379;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (380, 198, 1, 5, '2023-02-07', '322420230380');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-27' WHERE affaire_id = 380;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('198_380', 380, '2023-03-08', '2023-04-08', '25733', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 380;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-17' WHERE facture_id = '198_380';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-19', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 380;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (380, '198_380', '2023-03-22', '25733');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (381, 27, 1, 2, '2023-01-16', '322120230381');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-25', date_etude = '2023-02-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 381;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (382, 135, 1, 4, '2022-04-06', '322320220382');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-25', date_etude = '2022-05-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 382;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (383, 87, 1, 2, '2023-03-09', '322120230383');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-14' WHERE affaire_id = 383;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('87_383', 383, '2023-05-21', '2023-06-21', '22520', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-23', motif_annulation = 'non paiement coté client' WHERE affaire_id = 383;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (383, 383, NULL, 'non reussi', '2023-05-23');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (384, 36, 1, 5, '2023-02-08', '322420230384');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-06' WHERE affaire_id = 384;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('36_384', 384, '2023-04-08', '2023-05-08', '1482', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 384;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-18' WHERE facture_id = '36_384';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-22', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 384;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (384, '36_384', '2023-04-27', '1482');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (385, 170, 1, 2, '2022-03-14', '322120220385');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-31' WHERE affaire_id = 385;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('170_385', 385, '2022-04-05', '2022-05-05', '17637', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 385;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-15' WHERE facture_id = '170_385';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-16', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 385;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (385, '170_385', '2022-04-20', '17637');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (386, 45, 1, 2, '2023-02-06', '322120230386');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-16' WHERE affaire_id = 386;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('45_386', 386, '2023-05-21', '2023-06-21', '29788', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 386;
UPDATE Facture SET status = 'paye', date_paiement = '2023-05-28' WHERE facture_id = '45_386';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-06-02' WHERE affaire_id = 386;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-05', motif_annulation = 'réalisation ratée' WHERE affaire_id = 386;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (387, 275, 1, 5, '2022-03-17', '322420220387');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-30', date_etude = '2022-04-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 387;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (388, 32, 1, 4, '2022-08-06', '322320220388');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-31' WHERE affaire_id = 388;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('32_388', 388, '2022-09-01', '2022-10-01', '599', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-09', motif_annulation = 'non paiement coté client' WHERE affaire_id = 388;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (388, 388, NULL, 'non reussi', '2022-09-09');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (389, 10, 1, 1, '2023-04-30', '322020230389');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-05' WHERE affaire_id = 389;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('10_389', 389, '2023-05-15', '2023-06-15', '14523', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 389;
UPDATE Facture SET status = 'paye', date_paiement = '2023-05-20' WHERE facture_id = '10_389';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-05-22' WHERE affaire_id = 389;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-27', motif_annulation = 'réalisation ratée' WHERE affaire_id = 389;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (390, 130, 1, 5, '2023-12-15', '322420230390');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-07-04', date_etude = '2024-01-05',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 390;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (391, 114, 1, 4, '2022-11-27', '322320220391');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-21', date_etude = '2023-01-03',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 391;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (392, 204, 1, 2, '2023-05-27', '322120230392');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-13' WHERE affaire_id = 392;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('204_392', 392, '2023-07-21', '2023-08-21', '23544', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-31', motif_annulation = 'non paiement coté client' WHERE affaire_id = 392;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (392, 392, NULL, 'non reussi', '2023-07-31');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (393, 269, 1, 1, '2023-10-29', '322020230393');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-30', date_etude = '2023-12-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 393;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (394, 118, 1, 5, '2023-09-16', '322420230394');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-16', date_etude = '2023-10-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 394;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (395, 258, 1, 3, '2023-04-02', '322220230395');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-30', date_etude = '2023-05-14',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 395;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (396, 193, 1, 5, '2023-12-20', '322420230396');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-21' WHERE affaire_id = 396;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('193_396', 396, '2023-12-24', '2024-01-24', '12150', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 396;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-02' WHERE facture_id = '193_396';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-05', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 396;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (396, '193_396', '2024-01-06', '12150');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (397, 242, 1, 1, '2022-03-13', '322020220397');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-01', date_etude = '2022-05-11',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 397;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (398, 105, 1, 2, '2022-09-06', '322120220398');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-18', date_etude = '2022-09-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 398;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (399, 278, 1, 3, '2023-03-30', '322220230399');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-15' WHERE affaire_id = 399;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('278_399', 399, '2023-06-23', '2023-07-23', '3352', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 399;
UPDATE Facture SET status = 'paye', date_paiement = '2023-06-28' WHERE facture_id = '278_399';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-01', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 399;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (399, '278_399', '2023-07-06', '3352');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (400, 115, 1, 4, '2023-04-23', '322320230400');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-07' WHERE affaire_id = 400;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('115_400', 400, '2023-05-16', '2023-06-16', '18889', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 400;
UPDATE Facture SET status = 'paye', date_paiement = '2023-05-26' WHERE facture_id = '115_400';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-05-28' WHERE affaire_id = 400;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-06-02' WHERE affaire_id = 400;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 400;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (401, 22, 1, 4, '2022-02-10', '322320220401');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-23' WHERE affaire_id = 401;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('22_401', 401, '2022-03-28', '2022-04-28', '1711', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 401;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-06' WHERE facture_id = '22_401';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-10', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 401;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (401, '22_401', '2022-04-15', '1711');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (402, 261, 1, 5, '2023-09-13', '322420230402');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-21' WHERE affaire_id = 402;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('261_402', 402, '2023-09-30', '2023-10-30', '15652', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 402;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-10' WHERE facture_id = '261_402';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-10-14' WHERE affaire_id = 402;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-10-16' WHERE affaire_id = 402;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 402;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (403, 274, 1, 1, '2022-04-22', '322020220403');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-27' WHERE affaire_id = 403;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('274_403', 403, '2022-07-01', '2022-08-01', '11124', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-07', motif_annulation = 'non paiement coté client' WHERE affaire_id = 403;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (403, 403, NULL, 'non reussi', '2022-07-07');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (404, 181, 1, 1, '2022-07-30', '322020220404');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-05', date_etude = '2022-09-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 404;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (405, 296, 1, 3, '2022-09-15', '322220220405');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-23', date_etude = '2022-10-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 405;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (406, 286, 1, 1, '2023-01-11', '322020230406');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-02', date_etude = '2023-03-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 406;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (407, 164, 1, 2, '2022-11-08', '322120220407');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-09' WHERE affaire_id = 407;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('164_407', 407, '2022-11-14', '2022-12-14', '25533', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-17', motif_annulation = 'non paiement coté client' WHERE affaire_id = 407;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (407, 407, NULL, 'non reussi', '2022-11-17');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (408, 228, 1, 4, '2023-08-02', '322320230408');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-05', date_etude = '2023-08-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 408;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (409, 75, 1, 5, '2023-01-06', '322420230409');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-05' WHERE affaire_id = 409;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('75_409', 409, '2023-03-09', '2023-04-09', '31778', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-17', motif_annulation = 'non paiement coté client' WHERE affaire_id = 409;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (409, 409, NULL, 'non reussi', '2023-03-17');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (410, 295, 1, 4, '2022-07-17', '322320220410');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-29', date_etude = '2022-08-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 410;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (411, 20, 1, 5, '2022-09-20', '322420220411');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-28', date_etude = '2022-11-05',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 411;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (412, 39, 1, 4, '2023-12-02', '322320230412');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-25' WHERE affaire_id = 412;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('39_412', 412, '2023-12-27', '2024-01-27', '13364', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-04', motif_annulation = 'non paiement coté client' WHERE affaire_id = 412;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (412, 412, NULL, 'non reussi', '2024-01-04');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (413, 25, 1, 5, '2023-03-26', '322420230413');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-01' WHERE affaire_id = 413;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('25_413', 413, '2023-06-05', '2023-07-05', '15330', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 413;
UPDATE Facture SET status = 'paye', date_paiement = '2023-06-14' WHERE facture_id = '25_413';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-06-17' WHERE affaire_id = 413;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-22', motif_annulation = 'réalisation ratée' WHERE affaire_id = 413;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (414, 21, 1, 1, '2023-12-06', '322020230414');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-07', date_etude = '2024-01-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 414;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (415, 277, 1, 2, '2022-09-24', '322120220415');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-09' WHERE affaire_id = 415;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('277_415', 415, '2022-12-10', '2023-01-10', '16041', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-17', motif_annulation = 'non paiement coté client' WHERE affaire_id = 415;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (415, 415, NULL, 'non reussi', '2022-12-17');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (416, 279, 1, 3, '2023-09-02', '322220230416');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-08' WHERE affaire_id = 416;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('279_416', 416, '2023-12-15', '2024-01-15', '29872', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-17', motif_annulation = 'non paiement coté client' WHERE affaire_id = 416;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (416, 416, NULL, 'non reussi', '2023-12-17');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (417, 81, 1, 4, '2023-04-19', '322320230417');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-08' WHERE affaire_id = 417;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('81_417', 417, '2023-06-11', '2023-07-11', '3528', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 417;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (417, 417, NULL, 'non reussi', '2023-06-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (418, 180, 1, 4, '2022-06-04', '322320220418');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-14' WHERE affaire_id = 418;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('180_418', 418, '2022-08-19', '2022-09-19', '24075', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 418;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-22' WHERE facture_id = '180_418';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-27', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 418;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (418, '180_418', '2022-08-30', '24075');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (419, 297, 1, 4, '2022-06-26', '322320220419');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-13', date_etude = '2022-08-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 419;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (420, 32, 1, 3, '2022-04-13', '322220220420');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-20', date_etude = '2022-04-16',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 420;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (421, 183, 1, 2, '2023-04-11', '322120230421');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-13', date_etude = '2023-05-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 421;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (422, 111, 1, 1, '2022-12-20', '322020220422');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-19' WHERE affaire_id = 422;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('111_422', 422, '2023-02-26', '2023-03-26', '15545', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-05', motif_annulation = 'non paiement coté client' WHERE affaire_id = 422;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (422, 422, NULL, 'non reussi', '2023-03-05');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (423, 270, 1, 1, '2022-04-17', '322020220423');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-21' WHERE affaire_id = 423;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('270_423', 423, '2022-05-22', '2022-06-22', '29376', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-29', motif_annulation = 'non paiement coté client' WHERE affaire_id = 423;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (423, 423, NULL, 'non reussi', '2022-05-29');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (424, 297, 1, 2, '2023-01-12', '322120230424');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-09' WHERE affaire_id = 424;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('297_424', 424, '2023-02-17', '2023-03-17', '3785', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 424;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (424, 424, NULL, 'non reussi', '2023-02-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (425, 269, 1, 4, '2023-03-14', '322320230425');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-29', date_etude = '2023-04-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 425;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (426, 201, 1, 5, '2022-12-13', '322420220426');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-15', date_etude = '2023-02-05',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 426;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (427, 177, 1, 4, '2022-07-04', '322320220427');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-16', date_etude = '2022-07-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 427;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (428, 191, 1, 1, '2023-01-16', '322020230428');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-28', date_etude = '2023-03-14',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 428;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (429, 133, 1, 1, '2022-09-22', '322020220429');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-01' WHERE affaire_id = 429;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('133_429', 429, '2022-11-06', '2022-12-06', '28802', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-16', motif_annulation = 'non paiement coté client' WHERE affaire_id = 429;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (429, 429, NULL, 'non reussi', '2022-11-16');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (430, 94, 1, 1, '2023-12-07', '322020230430');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-06-08', date_etude = '2024-01-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 430;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (431, 298, 1, 3, '2023-01-30', '322220230431');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-28', date_etude = '2023-03-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 431;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (432, 279, 1, 4, '2022-10-28', '322320220432');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-10' WHERE affaire_id = 432;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('279_432', 432, '2023-01-17', '2023-02-17', '7334', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 432;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-24' WHERE facture_id = '279_432';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-26', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 432;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (432, '279_432', '2023-01-31', '7334');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (433, 26, 1, 5, '2023-04-28', '322420230433');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-12', date_etude = '2023-05-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 433;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (434, 149, 1, 4, '2023-08-09', '322320230434');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-23', date_etude = '2023-08-13',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 434;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (435, 110, 1, 2, '2022-12-17', '322120220435');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-31' WHERE affaire_id = 435;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('110_435', 435, '2023-01-02', '2023-02-02', '30363', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 435;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-11' WHERE facture_id = '110_435';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-01-14' WHERE affaire_id = 435;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-01-16' WHERE affaire_id = 435;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 435;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (436, 214, 1, 4, '2022-02-01', '322320220436');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-18', date_etude = '2022-03-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 436;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (437, 111, 1, 3, '2023-06-27', '322220230437');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-17' WHERE affaire_id = 437;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('111_437', 437, '2023-08-22', '2023-09-22', '12671', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 437;
UPDATE Facture SET status = 'paye', date_paiement = '2023-09-01' WHERE facture_id = '111_437';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-09-06' WHERE affaire_id = 437;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-09-10' WHERE affaire_id = 437;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 437;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (438, 28, 1, 2, '2023-05-27', '322120230438');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-01' WHERE affaire_id = 438;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('28_438', 438, '2023-06-11', '2023-07-11', '25722', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-21', motif_annulation = 'non paiement coté client' WHERE affaire_id = 438;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (438, 438, NULL, 'non reussi', '2023-06-21');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (439, 212, 1, 2, '2023-01-16', '322120230439');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-06' WHERE affaire_id = 439;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('212_439', 439, '2023-03-13', '2023-04-13', '27877', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 439;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-21' WHERE facture_id = '212_439';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-24', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 439;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (439, '212_439', '2023-03-27', '27877');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (440, 90, 1, 1, '2022-08-14', '322020220440');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-17', date_etude = '2022-09-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 440;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (441, 134, 1, 1, '2022-06-26', '322020220441');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-12' WHERE affaire_id = 441;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('134_441', 441, '2022-09-14', '2022-10-14', '18977', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-16', motif_annulation = 'non paiement coté client' WHERE affaire_id = 441;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (441, 441, NULL, 'non reussi', '2022-09-16');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (442, 224, 1, 3, '2022-02-17', '322220220442');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-25' WHERE affaire_id = 442;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('224_442', 442, '2022-03-28', '2022-04-28', '2425', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 442;
UPDATE Facture SET status = 'paye', date_paiement = '2022-03-30' WHERE facture_id = '224_442';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-04', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 442;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (442, '224_442', '2022-04-08', '2425');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (443, 156, 1, 2, '2022-10-26', '322120220443');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-19', date_etude = '2022-11-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 443;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (444, 96, 1, 1, '2022-09-11', '322020220444');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-01', date_etude = '2022-09-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 444;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (445, 260, 1, 4, '2022-09-06', '322320220445');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-26', date_etude = '2022-11-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 445;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (446, 21, 1, 5, '2023-10-08', '322420230446');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-26' WHERE affaire_id = 446;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('21_446', 446, '2024-01-04', '2024-02-04', '15517', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 446;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-07' WHERE facture_id = '21_446';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-11', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 446;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (446, '21_446', '2024-01-13', '15517');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (447, 63, 1, 3, '2023-02-21', '322220230447');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-22' WHERE affaire_id = 447;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('63_447', 447, '2023-02-25', '2023-03-25', '4375', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-07', motif_annulation = 'non paiement coté client' WHERE affaire_id = 447;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (447, 447, NULL, 'non reussi', '2023-03-07');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (448, 40, 1, 4, '2023-12-01', '322320230448');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-16' WHERE affaire_id = 448;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('40_448', 448, '2024-01-22', '2024-02-22', '11326', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-27', motif_annulation = 'non paiement coté client' WHERE affaire_id = 448;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (448, 448, NULL, 'non reussi', '2024-01-27');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (449, 52, 1, 2, '2023-12-18', '322120230449');
UPDATE Affaire SET status_id = 2, date_etude = '2024-03-22' WHERE affaire_id = 449;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('52_449', 449, '2024-04-01', '2024-05-01', '19211', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-11', motif_annulation = 'non paiement coté client' WHERE affaire_id = 449;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (449, 449, NULL, 'non reussi', '2024-04-11');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (450, 171, 1, 4, '2022-06-15', '322320220450');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-24' WHERE affaire_id = 450;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('171_450', 450, '2022-07-30', '2022-08-30', '5467', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 450;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-08' WHERE facture_id = '171_450';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-11', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 450;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (450, '171_450', '2022-08-14', '5467');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (451, 286, 1, 5, '2023-12-28', '322420230451');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-28' WHERE affaire_id = 451;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('286_451', 451, '2024-02-03', '2024-03-03', '11756', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-05', motif_annulation = 'non paiement coté client' WHERE affaire_id = 451;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (451, 451, NULL, 'non reussi', '2024-02-05');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (452, 147, 1, 5, '2023-08-25', '322420230452');
UPDATE Affaire SET status_id = 2, date_etude = '2023-09-06' WHERE affaire_id = 452;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('147_452', 452, '2023-09-14', '2023-10-14', '2232', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-23', motif_annulation = 'non paiement coté client' WHERE affaire_id = 452;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (452, 452, NULL, 'non reussi', '2023-09-23');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (453, 230, 1, 2, '2022-12-13', '322120220453');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-03', date_etude = '2023-01-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 453;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (454, 254, 1, 3, '2023-08-20', '322220230454');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-16', date_etude = '2023-10-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 454;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (455, 108, 1, 2, '2022-08-28', '322120220455');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-21', date_etude = '2022-09-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 455;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (456, 72, 1, 5, '2023-02-11', '322420230456');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-23', date_etude = '2023-03-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 456;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (457, 130, 1, 5, '2022-12-27', '322420220457');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-05' WHERE affaire_id = 457;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('130_457', 457, '2023-03-07', '2023-04-07', '1162', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 457;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-12' WHERE facture_id = '130_457';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-03-15' WHERE affaire_id = 457;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-18', motif_annulation = 'réalisation ratée' WHERE affaire_id = 457;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (458, 115, 1, 5, '2022-08-19', '322420220458');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-15' WHERE affaire_id = 458;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('115_458', 458, '2022-09-17', '2022-10-17', '16336', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 458;
UPDATE Facture SET status = 'paye', date_paiement = '2022-09-20' WHERE facture_id = '115_458';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-25', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 458;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (458, '115_458', '2022-09-28', '16336');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (459, 116, 1, 3, '2023-11-10', '322220230459');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-01', date_etude = '2023-11-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 459;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (460, 92, 1, 4, '2022-12-09', '322320220460');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-14', date_etude = '2023-01-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 460;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (461, 125, 1, 5, '2022-07-23', '322420220461');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-20', date_etude = '2022-09-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 461;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (462, 121, 1, 4, '2023-03-28', '322320230462');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-15', date_etude = '2023-05-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 462;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (463, 68, 1, 4, '2023-08-11', '322320230463');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-18', date_etude = '2023-09-19',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 463;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (464, 245, 1, 4, '2023-11-28', '322320230464');
UPDATE Affaire SET status_id = 2, date_etude = '2024-03-03' WHERE affaire_id = 464;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('245_464', 464, '2024-03-04', '2024-04-04', '181', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 464;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (464, 464, NULL, 'non reussi', '2024-03-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (465, 120, 1, 4, '2022-09-12', '322320220465');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-14' WHERE affaire_id = 465;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('120_465', 465, '2022-12-16', '2023-01-16', '2587', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 465;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-17' WHERE facture_id = '120_465';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-12-20' WHERE affaire_id = 465;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-23', motif_annulation = 'réalisation ratée' WHERE affaire_id = 465;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (466, 264, 1, 5, '2022-08-16', '322420220466');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-27', date_etude = '2022-09-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 466;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (467, 50, 1, 2, '2022-11-13', '322120220467');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-08', date_etude = '2022-11-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 467;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (468, 122, 1, 1, '2022-04-11', '322020220468');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-09' WHERE affaire_id = 468;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('122_468', 468, '2022-07-12', '2022-08-12', '17098', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-18', motif_annulation = 'non paiement coté client' WHERE affaire_id = 468;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (468, 468, NULL, 'non reussi', '2022-07-18');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (469, 205, 1, 3, '2022-01-02', '322220220469');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-21', date_etude = '2022-02-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 469;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (470, 259, 1, 1, '2022-04-10', '322020220470');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-31' WHERE affaire_id = 470;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('259_470', 470, '2022-06-06', '2022-07-06', '3778', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 470;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (470, 470, NULL, 'non reussi', '2022-06-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (471, 287, 1, 4, '2022-10-15', '322320220471');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-30', date_etude = '2022-12-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 471;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (472, 106, 1, 4, '2023-06-06', '322320230472');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-11' WHERE affaire_id = 472;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('106_472', 472, '2023-07-16', '2023-08-16', '22612', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-23', motif_annulation = 'non paiement coté client' WHERE affaire_id = 472;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (472, 472, NULL, 'non reussi', '2023-07-23');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (473, 267, 1, 3, '2022-04-29', '322220220473');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-01' WHERE affaire_id = 473;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('267_473', 473, '2022-08-03', '2022-09-03', '26508', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 473;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-11' WHERE facture_id = '267_473';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-16', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 473;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (473, '267_473', '2022-08-20', '26508');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (474, 78, 1, 3, '2022-02-03', '322220220474');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-22' WHERE affaire_id = 474;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('78_474', 474, '2022-03-29', '2022-04-29', '11760', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-30', motif_annulation = 'non paiement coté client' WHERE affaire_id = 474;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (474, 474, NULL, 'non reussi', '2022-03-30');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (475, 48, 1, 2, '2022-06-10', '322120220475');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-18', date_etude = '2022-07-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 475;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (476, 202, 1, 2, '2023-11-22', '322120230476');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-14' WHERE affaire_id = 476;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('202_476', 476, '2023-12-16', '2024-01-16', '27444', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 476;
UPDATE Facture SET status = 'paye', date_paiement = '2023-12-24' WHERE facture_id = '202_476';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-25', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 476;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (476, '202_476', '2023-12-28', '27444');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (477, 228, 1, 1, '2023-06-22', '322020230477');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-09', date_etude = '2023-08-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 477;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (478, 246, 1, 4, '2023-06-03', '322320230478');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-09', date_etude = '2023-07-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 478;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (479, 274, 1, 2, '2023-01-31', '322120230479');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-05' WHERE affaire_id = 479;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('274_479', 479, '2023-05-09', '2023-06-09', '21542', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-11', motif_annulation = 'non paiement coté client' WHERE affaire_id = 479;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (479, 479, NULL, 'non reussi', '2023-05-11');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (480, 15, 1, 5, '2022-05-17', '322420220480');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-22' WHERE affaire_id = 480;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('15_480', 480, '2022-05-29', '2022-06-29', '12713', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-03', motif_annulation = 'non paiement coté client' WHERE affaire_id = 480;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (480, 480, NULL, 'non reussi', '2022-06-03');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (481, 43, 1, 5, '2023-09-12', '322420230481');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-06', date_etude = '2023-11-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 481;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (482, 132, 1, 3, '2023-10-04', '322220230482');
UPDATE Affaire SET status_id = 2, date_etude = '2023-12-23' WHERE affaire_id = 482;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('132_482', 482, '2023-12-26', '2024-01-26', '9258', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 482;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-02' WHERE facture_id = '132_482';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2024-01-07' WHERE affaire_id = 482;
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-12', motif_annulation = 'réalisation ratée' WHERE affaire_id = 482;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (483, 107, 1, 5, '2023-05-03', '322420230483');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-22' WHERE affaire_id = 483;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('107_483', 483, '2023-07-23', '2023-08-23', '20740', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 483;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-28' WHERE facture_id = '107_483';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-29', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 483;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (483, '107_483', '2023-08-02', '20740');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (484, 15, 1, 4, '2023-06-20', '322320230484');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-25', date_etude = '2023-07-29',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 484;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (485, 222, 1, 5, '2022-06-09', '322420220485');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-11' WHERE affaire_id = 485;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('222_485', 485, '2022-07-17', '2022-08-17', '8731', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 485;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (485, 485, NULL, 'non reussi', '2022-07-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (486, 10, 1, 1, '2023-05-14', '322020230486');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-05', date_etude = '2023-05-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 486;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (487, 181, 1, 1, '2022-09-16', '322020220487');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-06', date_etude = '2022-10-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 487;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (488, 64, 1, 1, '2023-07-16', '322020230488');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-05', date_etude = '2023-08-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 488;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (489, 144, 1, 4, '2022-11-01', '322320220489');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-11' WHERE affaire_id = 489;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('144_489', 489, '2023-01-18', '2023-02-18', '20206', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 489;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-26' WHERE facture_id = '144_489';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-01-30' WHERE affaire_id = 489;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-31', motif_annulation = 'réalisation ratée' WHERE affaire_id = 489;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (490, 173, 1, 4, '2022-10-04', '322320220490');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-28', date_etude = '2022-12-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 490;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (491, 216, 1, 5, '2023-05-28', '322420230491');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-11' WHERE affaire_id = 491;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('216_491', 491, '2023-06-21', '2023-07-21', '27585', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 491;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-01' WHERE facture_id = '216_491';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-02', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 491;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (491, '216_491', '2023-07-04', '27585');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (492, 300, 1, 5, '2022-08-07', '322420220492');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-02' WHERE affaire_id = 492;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('300_492', 492, '2022-10-06', '2022-11-06', '21491', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-11', motif_annulation = 'non paiement coté client' WHERE affaire_id = 492;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (492, 492, NULL, 'non reussi', '2022-10-11');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (493, 143, 1, 3, '2023-12-15', '322220230493');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-07-12', date_etude = '2024-02-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 493;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (494, 138, 1, 5, '2022-02-04', '322420220494');
UPDATE Affaire SET status_id = 2, date_etude = '2022-02-12' WHERE affaire_id = 494;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('138_494', 494, '2022-02-20', '2022-03-20', '20577', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-02-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 494;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (494, 494, NULL, 'non reussi', '2022-02-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (495, 23, 1, 5, '2022-12-31', '322420220495');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-17' WHERE affaire_id = 495;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('23_495', 495, '2023-02-26', '2023-03-26', '14001', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 495;
UPDATE Facture SET status = 'paye', date_paiement = '2023-03-06' WHERE facture_id = '23_495';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-07', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 495;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (495, '23_495', '2023-03-08', '14001');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (496, 229, 1, 4, '2023-03-12', '322320230496');
UPDATE Affaire SET status_id = 2, date_etude = '2023-04-01' WHERE affaire_id = 496;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('229_496', 496, '2023-04-04', '2023-05-04', '782', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 496;
UPDATE Facture SET status = 'paye', date_paiement = '2023-04-09' WHERE facture_id = '229_496';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-04-13' WHERE affaire_id = 496;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-04-17' WHERE affaire_id = 496;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 496;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (497, 32, 1, 3, '2023-09-21', '322220230497');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-11', date_etude = '2023-11-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 497;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (498, 226, 1, 5, '2022-12-05', '322420220498');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-07', date_etude = '2023-02-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 498;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (499, 194, 1, 3, '2022-08-23', '322220220499');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-04', date_etude = '2022-10-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 499;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (500, 83, 1, 3, '2022-04-08', '322220220500');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-28', date_etude = '2022-04-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 500;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (501, 43, 1, 2, '2022-09-29', '322120220501');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-31' WHERE affaire_id = 501;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('43_501', 501, '2022-11-10', '2022-12-10', '3374', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 501;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (501, 501, NULL, 'non reussi', '2022-11-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (502, 1, 1, 1, '2023-01-28', '322020230502');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-30', date_etude = '2023-03-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 502;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (503, 42, 1, 1, '2023-06-22', '322020230503');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-25', date_etude = '2023-06-25',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 503;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (504, 250, 1, 5, '2022-06-25', '322420220504');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-25' WHERE affaire_id = 504;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('250_504', 504, '2022-08-27', '2022-09-27', '29433', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-04', motif_annulation = 'non paiement coté client' WHERE affaire_id = 504;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (504, 504, NULL, 'non reussi', '2022-09-04');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (505, 205, 1, 2, '2022-11-25', '322120220505');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-12-18', date_etude = '2022-11-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 505;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (506, 297, 1, 5, '2023-02-22', '322420230506');
UPDATE Affaire SET status_id = 2, date_etude = '2023-03-23' WHERE affaire_id = 506;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('297_506', 506, '2023-03-31', '2023-05-01', '20510', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 506;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (506, 506, NULL, 'non reussi', '2023-04-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (507, 87, 1, 5, '2022-11-21', '322420220507');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-06' WHERE affaire_id = 507;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('87_507', 507, '2023-01-14', '2023-02-14', '25496', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 507;
UPDATE Facture SET status = 'paye', date_paiement = '2023-01-23' WHERE facture_id = '87_507';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-28', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 507;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (507, '87_507', '2023-02-01', '25496');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (508, 51, 1, 2, '2023-03-08', '322120230508');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-25', date_etude = '2023-03-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 508;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (509, 189, 1, 5, '2023-06-04', '322420230509');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-23', date_etude = '2023-07-17',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 509;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (510, 221, 1, 2, '2022-02-27', '322120220510');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-01' WHERE affaire_id = 510;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('221_510', 510, '2022-06-04', '2022-07-04', '28653', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-07', motif_annulation = 'non paiement coté client' WHERE affaire_id = 510;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (510, 510, NULL, 'non reussi', '2022-06-07');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (511, 11, 1, 5, '2022-12-19', '322420220511');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-29', date_etude = '2023-01-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 511;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (512, 67, 1, 1, '2022-09-18', '322020220512');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-02', date_etude = '2022-11-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 512;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (513, 232, 1, 1, '2022-04-22', '322020220513');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-23' WHERE affaire_id = 513;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('232_513', 513, '2022-04-30', '2022-05-30', '14399', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 513;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (513, 513, NULL, 'non reussi', '2022-05-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (514, 125, 1, 4, '2022-07-12', '322320220514');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-02', date_etude = '2022-07-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 514;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (515, 127, 1, 1, '2022-04-29', '322020220515');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-12', date_etude = '2022-06-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 515;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (516, 205, 1, 5, '2023-12-06', '322420230516');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-25', date_etude = '2023-12-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 516;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (517, 147, 1, 4, '2022-04-15', '322320220517');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-28' WHERE affaire_id = 517;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('147_517', 517, '2022-05-06', '2022-06-06', '5408', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-05-11', motif_annulation = 'non paiement coté client' WHERE affaire_id = 517;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (517, 517, NULL, 'non reussi', '2022-05-11');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (518, 294, 1, 3, '2023-03-24', '322220230518');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-04', date_etude = '2023-04-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 518;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (519, 192, 1, 5, '2022-09-13', '322420220519');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-25' WHERE affaire_id = 519;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('192_519', 519, '2022-10-28', '2022-11-28', '12469', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-01', motif_annulation = 'non paiement coté client' WHERE affaire_id = 519;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (519, 519, NULL, 'non reussi', '2022-11-01');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (520, 152, 1, 5, '2022-09-21', '322420220520');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-18', date_etude = '2022-10-03',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 520;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (521, 179, 1, 3, '2022-04-06', '322220220521');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-08' WHERE affaire_id = 521;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('179_521', 521, '2022-07-15', '2022-08-15', '31292', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 521;
UPDATE Facture SET status = 'paye', date_paiement = '2022-07-24' WHERE facture_id = '179_521';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-07-26' WHERE affaire_id = 521;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-29', motif_annulation = 'réalisation ratée' WHERE affaire_id = 521;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (522, 166, 1, 4, '2022-04-28', '322320220522');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-04' WHERE affaire_id = 522;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('166_522', 522, '2022-08-10', '2022-09-10', '15072', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 522;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (522, 522, NULL, 'non reussi', '2022-08-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (523, 291, 1, 3, '2023-11-07', '322220230523');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-03', date_etude = '2023-12-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 523;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (524, 285, 1, 3, '2022-07-22', '322220220524');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-21', date_etude = '2022-09-09',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 524;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (525, 95, 1, 3, '2023-04-14', '322220230525');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-24', date_etude = '2023-05-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 525;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (526, 262, 1, 5, '2022-04-06', '322420220526');
UPDATE Affaire SET status_id = 2, date_etude = '2022-06-18' WHERE affaire_id = 526;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('262_526', 526, '2022-06-20', '2022-07-20', '28896', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 526;
UPDATE Facture SET status = 'paye', date_paiement = '2022-06-25' WHERE facture_id = '262_526';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-06-29' WHERE affaire_id = 526;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-30', motif_annulation = 'réalisation ratée' WHERE affaire_id = 526;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (527, 71, 1, 2, '2023-01-29', '322120230527');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-01', date_etude = '2023-03-20',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 527;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (528, 66, 1, 5, '2023-08-26', '322420230528');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-07', date_etude = '2023-09-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 528;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (529, 195, 1, 4, '2023-03-13', '322320230529');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-04-22', date_etude = '2023-03-22',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 529;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (530, 243, 1, 5, '2023-04-23', '322420230530');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-23' WHERE affaire_id = 530;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('243_530', 530, '2023-07-27', '2023-08-27', '32359', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 530;
UPDATE Facture SET status = 'paye', date_paiement = '2023-08-05' WHERE facture_id = '243_530';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-08', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 530;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (530, '243_530', '2023-08-09', '32359');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (531, 239, 1, 1, '2022-03-11', '322020220531');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-21', date_etude = '2022-05-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 531;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (532, 285, 1, 5, '2022-11-11', '322420220532');
UPDATE Affaire SET status_id = 2, date_etude = '2022-12-24' WHERE affaire_id = 532;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('285_532', 532, '2022-12-31', '2023-01-31', '5944', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-10', motif_annulation = 'non paiement coté client' WHERE affaire_id = 532;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (532, 532, NULL, 'non reussi', '2023-01-10');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (533, 297, 1, 2, '2022-06-13', '322120220533');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-04', date_etude = '2022-07-12',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 533;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (534, 264, 1, 4, '2023-09-07', '322320230534');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-20', date_etude = '2023-10-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 534;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (535, 212, 1, 2, '2023-09-22', '322120230535');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-23', date_etude = '2023-11-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 535;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (536, 44, 1, 5, '2022-08-04', '322420220536');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-29' WHERE affaire_id = 536;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('44_536', 536, '2022-11-04', '2022-12-04', '4519', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 536;
UPDATE Facture SET status = 'paye', date_paiement = '2022-11-08' WHERE facture_id = '44_536';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-11-09' WHERE affaire_id = 536;
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-10', motif_annulation = 'réalisation ratée' WHERE affaire_id = 536;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (537, 15, 1, 2, '2022-02-16', '322120220537');
UPDATE Affaire SET status_id = 2, date_etude = '2022-02-21' WHERE affaire_id = 537;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('15_537', 537, '2022-03-03', '2022-04-03', '30405', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 537;
UPDATE Facture SET status = 'paye', date_paiement = '2022-03-13' WHERE facture_id = '15_537';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-15', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 537;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (537, '15_537', '2022-03-16', '30405');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (538, 242, 1, 4, '2022-06-11', '322320220538');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-05' WHERE affaire_id = 538;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('242_538', 538, '2022-09-10', '2022-10-10', '2443', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-15', motif_annulation = 'non paiement coté client' WHERE affaire_id = 538;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (538, 538, NULL, 'non reussi', '2022-09-15');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (539, 131, 1, 1, '2023-05-03', '322020230539');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-22' WHERE affaire_id = 539;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('131_539', 539, '2023-08-01', '2023-09-01', '10280', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-09', motif_annulation = 'non paiement coté client' WHERE affaire_id = 539;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (539, 539, NULL, 'non reussi', '2023-08-09');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (540, 149, 1, 4, '2023-01-06', '322320230540');
UPDATE Affaire SET status_id = 2, date_etude = '2023-01-26' WHERE affaire_id = 540;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('149_540', 540, '2023-01-29', '2023-03-01', '27930', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-03', motif_annulation = 'non paiement coté client' WHERE affaire_id = 540;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (540, 540, NULL, 'non reussi', '2023-02-03');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (541, 89, 1, 2, '2022-08-19', '322120220541');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-08' WHERE affaire_id = 541;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('89_541', 541, '2022-09-14', '2022-10-14', '21288', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-24', motif_annulation = 'non paiement coté client' WHERE affaire_id = 541;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (541, 541, NULL, 'non reussi', '2022-09-24');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (542, 171, 1, 1, '2022-09-27', '322020220542');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-02', date_etude = '2022-09-30',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 542;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (543, 113, 1, 3, '2023-11-25', '322220230543');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-13', date_etude = '2024-01-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 543;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (544, 31, 1, 2, '2023-01-18', '322120230544');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-02', date_etude = '2023-02-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 544;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (545, 144, 1, 4, '2022-03-19', '322320220545');
UPDATE Affaire SET status_id = 2, date_etude = '2022-05-26' WHERE affaire_id = 545;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('144_545', 545, '2022-05-29', '2022-06-29', '7599', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-06-07', motif_annulation = 'non paiement coté client' WHERE affaire_id = 545;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (545, 545, NULL, 'non reussi', '2022-06-07');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (546, 223, 1, 2, '2023-06-02', '322120230546');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-28' WHERE affaire_id = 546;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('223_546', 546, '2023-09-04', '2023-10-04', '1603', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-11', motif_annulation = 'non paiement coté client' WHERE affaire_id = 546;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (546, 546, NULL, 'non reussi', '2023-09-11');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (547, 141, 1, 5, '2022-07-04', '322420220547');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-20', date_etude = '2022-08-05',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 547;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (548, 140, 1, 1, '2022-10-10', '322020220548');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-26', date_etude = '2022-12-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 548;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (549, 83, 1, 1, '2022-07-13', '322020220549');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-27' WHERE affaire_id = 549;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('83_549', 549, '2022-08-30', '2022-09-30', '25574', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-01', motif_annulation = 'non paiement coté client' WHERE affaire_id = 549;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (549, 549, NULL, 'non reussi', '2022-09-01');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (550, 20, 1, 1, '2023-03-30', '322020230550');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-21', date_etude = '2023-04-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 550;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (551, 43, 1, 2, '2022-10-25', '322120220551');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-05', date_etude = '2022-12-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 551;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (552, 265, 1, 1, '2023-12-28', '322020230552');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-04' WHERE affaire_id = 552;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('265_552', 552, '2024-01-05', '2024-02-05', '11969', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 552;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-14' WHERE facture_id = '265_552';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-18', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 552;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (552, '265_552', '2024-01-20', '11969');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (553, 234, 1, 3, '2023-05-15', '322220230553');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-10', date_etude = '2023-07-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 553;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (554, 250, 1, 4, '2023-11-19', '322320230554');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-10', date_etude = '2024-01-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 554;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (555, 210, 1, 3, '2023-02-15', '322220230555');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-03' WHERE affaire_id = 555;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('210_555', 555, '2023-05-04', '2023-06-04', '8753', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 555;
UPDATE Facture SET status = 'paye', date_paiement = '2023-05-12' WHERE facture_id = '210_555';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-05-16' WHERE affaire_id = 555;
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-17', motif_annulation = 'réalisation ratée' WHERE affaire_id = 555;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (556, 25, 1, 4, '2023-10-30', '322320230556');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-05-17', date_etude = '2023-11-14',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 556;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (557, 115, 1, 1, '2022-09-24', '322020220557');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-10', date_etude = '2022-11-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 557;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (558, 248, 1, 5, '2023-08-23', '322420230558');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-06', date_etude = '2023-10-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 558;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (559, 188, 1, 2, '2023-01-30', '322120230559');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-07', date_etude = '2023-02-06',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 559;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (560, 99, 1, 3, '2022-07-01', '322220220560');
UPDATE Affaire SET status_id = 2, date_etude = '2022-09-12' WHERE affaire_id = 560;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('99_560', 560, '2022-09-21', '2022-10-21', '7694', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 560;
UPDATE Facture SET status = 'paye', date_paiement = '2022-09-27' WHERE facture_id = '99_560';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-09-29' WHERE affaire_id = 560;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-10-01' WHERE affaire_id = 560;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 560;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (561, 184, 1, 5, '2022-09-17', '322420220561');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-04', date_etude = '2022-10-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 561;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (562, 140, 1, 3, '2023-10-11', '322220230562');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-02', date_etude = '2023-12-01',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 562;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (563, 278, 1, 1, '2022-07-02', '322020220563');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-21', date_etude = '2022-08-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 563;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (564, 163, 1, 5, '2023-04-17', '322420230564');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-08' WHERE affaire_id = 564;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('163_564', 564, '2023-05-15', '2023-06-15', '13019', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-25', motif_annulation = 'non paiement coté client' WHERE affaire_id = 564;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (564, 564, NULL, 'non reussi', '2023-05-25');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (565, 58, 1, 3, '2022-04-04', '322220220565');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-17', date_etude = '2022-05-23',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 565;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (566, 48, 1, 4, '2023-10-13', '322320230566');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-12-31', date_etude = '2023-11-15',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 566;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (567, 221, 1, 4, '2022-07-18', '322320220567');
UPDATE Affaire SET status_id = 2, date_etude = '2022-10-24' WHERE affaire_id = 567;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('221_567', 567, '2022-10-28', '2022-11-28', '20964', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-06', motif_annulation = 'non paiement coté client' WHERE affaire_id = 567;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (567, 567, NULL, 'non reussi', '2022-11-06');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (568, 217, 1, 3, '2023-10-07', '322220230568');
UPDATE Affaire SET status_id = 2, date_etude = '2024-01-14' WHERE affaire_id = 568;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('217_568', 568, '2024-01-15', '2024-02-15', '31273', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 568;
UPDATE Facture SET status = 'paye', date_paiement = '2024-01-25' WHERE facture_id = '217_568';
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-29', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 568;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (568, '217_568', '2024-02-03', '31273');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (569, 113, 1, 2, '2022-01-05', '322120220569');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-02' WHERE affaire_id = 569;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('113_569', 569, '2022-03-06', '2022-04-06', '12624', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-03-08', motif_annulation = 'non paiement coté client' WHERE affaire_id = 569;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (569, 569, NULL, 'non reussi', '2022-03-08');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (570, 94, 1, 3, '2022-03-23', '322220220570');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-07-16', date_etude = '2022-05-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 570;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (571, 85, 1, 2, '2023-05-15', '322120230571');
UPDATE Affaire SET status_id = 2, date_etude = '2023-06-16' WHERE affaire_id = 571;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('85_571', 571, '2023-06-23', '2023-07-23', '15929', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 571;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-02' WHERE facture_id = '85_571';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-07', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 571;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (571, '85_571', '2023-07-08', '15929');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (572, 165, 1, 4, '2022-06-13', '322320220572');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-11-18', date_etude = '2022-07-28',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 572;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (573, 30, 1, 1, '2022-08-05', '322020220573');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-10-11', date_etude = '2022-10-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 573;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (574, 164, 1, 3, '2023-07-22', '322220230574');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-13' WHERE affaire_id = 574;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('164_574', 574, '2023-08-21', '2023-09-21', '23344', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-22', motif_annulation = 'non paiement coté client' WHERE affaire_id = 574;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (574, 574, NULL, 'non reussi', '2023-08-22');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (575, 189, 1, 3, '2022-09-19', '322220220575');
UPDATE Affaire SET status_id = 2, date_etude = '2022-11-25' WHERE affaire_id = 575;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('189_575', 575, '2022-11-30', '2022-12-30', '27868', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 575;
UPDATE Facture SET status = 'paye', date_paiement = '2022-12-04' WHERE facture_id = '189_575';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-12-08' WHERE affaire_id = 575;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-12-13' WHERE affaire_id = 575;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 575;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (576, 155, 1, 2, '2023-12-26', '322120230576');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-06-22', date_etude = '2024-01-18',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 576;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (577, 38, 1, 1, '2022-05-19', '322020220577');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-01-19', date_etude = '2022-07-03',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 577;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (578, 125, 1, 1, '2022-06-25', '322020220578');
UPDATE Affaire SET status_id = 2, date_etude = '2022-07-27' WHERE affaire_id = 578;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('125_578', 578, '2022-07-30', '2022-08-30', '12993', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 578;
UPDATE Facture SET status = 'paye', date_paiement = '2022-08-05' WHERE facture_id = '125_578';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-08-09' WHERE affaire_id = 578;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-08-12' WHERE affaire_id = 578;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 578;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (579, 266, 1, 4, '2023-10-17', '322320230579');
UPDATE Affaire SET status_id = 2, date_etude = '2023-10-20' WHERE affaire_id = 579;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('266_579', 579, '2023-10-23', '2023-11-23', '8820', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 579;
UPDATE Facture SET status = 'paye', date_paiement = '2023-10-25' WHERE facture_id = '266_579';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-10-30', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 579;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (579, '266_579', '2023-11-04', '8820');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (580, 75, 1, 5, '2023-05-20', '322420230580');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-06-02', date_etude = '2023-05-21',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 580;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (581, 290, 1, 2, '2023-06-04', '322120230581');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-15', date_etude = '2023-06-26',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 581;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (582, 249, 1, 3, '2022-01-19', '322220220582');
UPDATE Affaire SET status_id = 2, date_etude = '2022-03-19' WHERE affaire_id = 582;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('249_582', 582, '2022-03-21', '2022-04-21', '26382', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 582;
UPDATE Facture SET status = 'paye', date_paiement = '2022-03-29' WHERE facture_id = '249_582';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2022-03-31' WHERE affaire_id = 582;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2022-04-04' WHERE affaire_id = 582;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 582;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (583, 286, 1, 5, '2023-06-10', '322420230583');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-06', date_etude = '2023-07-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 583;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (584, 177, 1, 4, '2023-02-19', '322320230584');
UPDATE Affaire SET status_id = 2, date_etude = '2023-05-12' WHERE affaire_id = 584;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('177_584', 584, '2023-05-18', '2023-06-18', '26390', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-05-19', motif_annulation = 'non paiement coté client' WHERE affaire_id = 584;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (584, 584, NULL, 'non reussi', '2023-05-19');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (585, 204, 1, 1, '2023-05-23', '322020230585');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-09-28', date_etude = '2023-07-08',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 585;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (586, 193, 1, 5, '2023-02-16', '322420230586');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-28' WHERE affaire_id = 586;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('193_586', 586, '2023-03-10', '2023-04-10', '14364', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-03-15', motif_annulation = 'non paiement coté client' WHERE affaire_id = 586;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (586, 586, NULL, 'non reussi', '2023-03-15');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (587, 4, 1, 5, '2023-09-12', '322420230587');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-11-23', date_etude = '2023-10-07',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 587;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (588, 22, 1, 5, '2023-06-09', '322420230588');
UPDATE Affaire SET status_id = 2, date_etude = '2023-07-05' WHERE affaire_id = 588;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('22_588', 588, '2023-07-07', '2023-08-07', '2357', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 588;
UPDATE Facture SET status = 'paye', date_paiement = '2023-07-13' WHERE facture_id = '22_588';
UPDATE Affaire SET status_id = 7, date_annulation = '2023-07-16', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 588;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (588, '22_588', '2023-07-20', '2357');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (589, 110, 1, 4, '2023-11-28', '322320230589');
UPDATE Affaire SET status_id = 2, date_etude = '2024-02-07' WHERE affaire_id = 589;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('110_589', 589, '2024-02-17', '2024-03-17', '23957', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-20', motif_annulation = 'non paiement coté client' WHERE affaire_id = 589;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (589, 589, NULL, 'non reussi', '2024-02-20');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (590, 129, 1, 1, '2023-12-14', '322020230590');
UPDATE Affaire SET status_id = 2, date_etude = '2024-03-14' WHERE affaire_id = 590;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('129_590', 590, '2024-03-22', '2024-04-22', '13265', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-03-26', motif_annulation = 'non paiement coté client' WHERE affaire_id = 590;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (590, 590, NULL, 'non reussi', '2024-03-26');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (591, 243, 1, 5, '2022-11-19', '322420220591');
UPDATE Affaire SET status_id = 2, date_etude = '2023-02-03' WHERE affaire_id = 591;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('243_591', 591, '2023-02-07', '2023-03-07', '14997', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-02-13', motif_annulation = 'non paiement coté client' WHERE affaire_id = 591;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (591, 591, NULL, 'non reussi', '2023-02-13');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (592, 166, 1, 4, '2022-08-06', '322320220592');
UPDATE Affaire SET status_id = 2, date_etude = '2022-08-20' WHERE affaire_id = 592;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('166_592', 592, '2022-08-24', '2022-09-24', '2415', 'non paye');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-08-27', motif_annulation = 'non paiement coté client' WHERE affaire_id = 592;
INSERT INTO appel_offre (numero, affaire_id, date_selection, status, date_echec)
                    VALUES (592, 592, NULL, 'non reussi', '2022-08-27');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (593, 30, 1, 5, '2022-02-17', '322420220593');
UPDATE Affaire SET status_id = 7, date_annulation = '2022-09-11', date_etude = '2022-02-24',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 593;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (594, 258, 1, 1, '2023-10-23', '322020230594');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-01-20', date_etude = '2023-11-04',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 594;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (595, 280, 1, 3, '2023-08-06', '322220230595');
UPDATE Affaire SET status_id = 2, date_etude = '2023-08-22' WHERE affaire_id = 595;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('280_595', 595, '2023-08-24', '2023-09-24', '30315', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 595;
UPDATE Facture SET status = 'paye', date_paiement = '2023-09-01' WHERE facture_id = '280_595';
UPDATE Affaire SET status_id = 4, date_d_achèvement = '2023-09-04' WHERE affaire_id = 595;
UPDATE Affaire SET status_id = 5, date_de_mise_en_service = '2023-09-09' WHERE affaire_id = 595;
UPDATE Affaire SET status_id = 6 WHERE affaire_id = 595;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (596, 299, 1, 1, '2022-12-06', '322020220596');
UPDATE Affaire SET status_id = 7, date_annulation = '2023-08-13', date_etude = '2023-02-02',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 596;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (597, 279, 1, 5, '2023-12-12', '322420230597');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-04-04', date_etude = '2024-01-31',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 597;
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (598, 168, 1, 3, '2022-01-29', '322220220598');
UPDATE Affaire SET status_id = 2, date_etude = '2022-04-09' WHERE affaire_id = 598;
INSERT INTO Facture (facture_id, affaire_id, date_emission, date_echeance, montant, status)
		VALUES ('168_598', 598, '2022-04-18', '2022-05-18', '19978', 'non paye');
UPDATE Affaire SET status_id = 3 WHERE affaire_id = 598;
UPDATE Facture SET status = 'paye', date_paiement = '2022-04-23' WHERE facture_id = '168_598';
UPDATE Affaire SET status_id = 7, date_annulation = '2022-04-28', motif_annulation = 'appel doffres non retenu' WHERE affaire_id = 598;
INSERT INTO Remboursement (remboursement_id, facture_id, date_remboursement, montant) VALUES (598, '168_598', '2022-04-29', '19978');
INSERT INTO Affaire (affaire_id, client_id, status_id, district_id, date_creation, code_affaire)
    VALUES (599, 46, 1, 2, '2023-12-09', '322120230599');
UPDATE Affaire SET status_id = 7, date_annulation = '2024-02-29', date_etude = '2023-12-10',  motif_annulation = 'affaire impossible à realiser' WHERE affaire_id = 599;
