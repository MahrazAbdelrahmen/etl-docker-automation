BEGIN;

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

COMMIT;

BEGIN;

ALTER TABLE district
    ADD CONSTRAINT fk_district_region
    FOREIGN KEY (region_id) REFERENCES region(region_id)
    ON DELETE CASCADE;

ALTER TABLE affaire
    ADD CONSTRAINT fk_affaire_client
    FOREIGN KEY (client_id) REFERENCES client(id_client)
    ON DELETE CASCADE,
    ADD CONSTRAINT fk_affaire_status
    FOREIGN KEY (status_id) REFERENCES status_affaire(status_id)
    ON DELETE RESTRICT,
    ADD CONSTRAINT fk_affaire_district
    FOREIGN KEY (district_id) REFERENCES district(district_id)
    ON DELETE CASCADE;

ALTER TABLE facture
    ADD CONSTRAINT fk_facture_affaire
    FOREIGN KEY (affaire_id) REFERENCES affaire(affaire_id)
    ON DELETE CASCADE;


ALTER TABLE appel_offre
    ADD CONSTRAINT fk_appel_offre_affaire
    FOREIGN KEY (affaire_id) REFERENCES affaire(affaire_id)
    ON DELETE CASCADE,
    ADD CONSTRAINT fk_appel_offre_entreprise
    FOREIGN KEY (entreprise_id) REFERENCES entreprise(nom_entreprise)
    ON DELETE CASCADE;

COMMIT;

BEGIN;

CREATE OR REPLACE FUNCTION update_status_after_completion()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.date_d_achèvement IS NOT NULL AND OLD.status_id != 5 THEN
        UPDATE affaire
        SET status_id = 5
        WHERE affaire_id = NEW.affaire_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_status_after_completion
AFTER UPDATE ON affaire
FOR EACH ROW
EXECUTE FUNCTION update_status_after_completion();

COMMIT;

BEGIN;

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
BEFORE UPDATE OR DELETE ON affaire
FOR EACH ROW
EXECUTE FUNCTION prevent_finalized_modification();

COMMIT;

BEGIN;

CREATE OR REPLACE FUNCTION validate_cancellation_motive()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.status_id = 7 AND NEW.motif_annulation IS NULL THEN
        RAISE EXCEPTION 'Lannulation doit avoir un motif valide.';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_cancellation_motive
BEFORE UPDATE ON affaire
FOR EACH ROW
EXECUTE FUNCTION validate_cancellation_motive();

COMMIT;

BEGIN;

CREATE OR REPLACE FUNCTION update_status_after_selection()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.status_id = 3 THEN
        UPDATE affaire
        SET status_id = 4
        WHERE affaire_id = NEW.affaire_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_status_after_selection
BEFORE UPDATE ON affaire
FOR EACH ROW
EXECUTE FUNCTION update_status_after_selection();

COMMIT;

BEGIN;

CREATE OR REPLACE FUNCTION validate_facture_dates()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.date_emission IS NOT NULL AND NEW.date_emission > NEW.date_paiement THEN
        RAISE EXCEPTION 'La date démission doit être antérieure à la date de paiement.';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_facture_dates
BEFORE UPDATE ON facture
FOR EACH ROW
EXECUTE FUNCTION validate_facture_dates();

COMMIT;

a
BEGIN;
CREATE INDEX idx_client_id ON client(id_client);
CREATE INDEX idx_affaire_id ON affaire(affaire_id);
CREATE INDEX idx_facture_id ON facture(facture_id);
CREATE INDEX idx_ao_numero ON appel_offre(numero);
COMMIT;
