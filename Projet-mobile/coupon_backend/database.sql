

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE TABLE IF NOT EXISTS utilisateurs (
  id           SERIAL PRIMARY KEY,
  nom          VARCHAR(100) NOT NULL,
  prenom       VARCHAR(100) NOT NULL,
  email        VARCHAR(255) NOT NULL UNIQUE,
  mot_de_passe VARCHAR(255) NOT NULL,
  role         VARCHAR(20)  NOT NULL DEFAULT 'client'
                            CHECK (role IN ('client', 'commercant')),
  photo        VARCHAR(500),
  created_at   TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS categories (
  id    SERIAL PRIMARY KEY,
  nom   VARCHAR(100) NOT NULL,
  icone VARCHAR(10)  NOT NULL
);

CREATE TABLE IF NOT EXISTS commercants (
  id             SERIAL PRIMARY KEY,
  utilisateur_id INTEGER NOT NULL UNIQUE
                 REFERENCES utilisateurs(id) ON DELETE CASCADE,
  nom_boutique   VARCHAR(255) NOT NULL,
  adresse        TEXT,
  telephone      VARCHAR(20),
  latitude       DECIMAL(10, 8),
  longitude      DECIMAL(11, 8),
  created_at     TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS coupons (
  id            SERIAL PRIMARY KEY,
  commercant_id INTEGER      NOT NULL
                REFERENCES commercants(id) ON DELETE CASCADE,
  categorie_id  INTEGER      REFERENCES categories(id),
  titre         VARCHAR(255) NOT NULL,
  description   TEXT         NOT NULL,
  reduction     DECIMAL(5,2) NOT NULL CHECK (reduction > 0 AND reduction <= 100),
  code_promo    VARCHAR(50)  NOT NULL UNIQUE,
  date_debut    DATE         NOT NULL,
  date_fin      DATE         NOT NULL,
  image_url     VARCHAR(500),
  est_actif     BOOLEAN      NOT NULL DEFAULT TRUE,
  created_at    TIMESTAMP    DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS favoris (
  id             SERIAL PRIMARY KEY,
  utilisateur_id INTEGER NOT NULL REFERENCES utilisateurs(id) ON DELETE CASCADE,
  coupon_id      INTEGER NOT NULL REFERENCES coupons(id) ON DELETE CASCADE,
  created_at     TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (utilisateur_id, coupon_id)
);

CREATE TABLE IF NOT EXISTS utilisations (
  id               SERIAL PRIMARY KEY,
  utilisateur_id   INTEGER NOT NULL REFERENCES utilisateurs(id) ON DELETE CASCADE,
  coupon_id        INTEGER NOT NULL REFERENCES coupons(id) ON DELETE CASCADE,
  date_utilisation TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS coupon_views (
  id               SERIAL PRIMARY KEY,
  utilisateur_id   INTEGER NOT NULL REFERENCES utilisateurs(id) ON DELETE CASCADE,
  coupon_id        INTEGER NOT NULL REFERENCES coupons(id) ON DELETE CASCADE,
  viewed_at        TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);


INSERT INTO categories (nom, icone) VALUES
  ('Restaurant', '🍽️'), ('Mode', '👗'), ('Beauté', '💄'),
  ('Sport', '⚽'), ('Tech', '📱'), ('Épicerie', '🛒'),
  ('Santé', '💊'), ('Voyages', '✈️')
ON CONFLICT DO NOTHING;


INSERT INTO utilisateurs (nom, prenom, email, mot_de_passe, role) VALUES
  ('Dupont',  'Jean',   'client@test.com',
   encode(digest('password123','sha256'),'hex'), 'client'),
  ('Martin', 'Sophie', 'commercant@test.com',
   encode(digest('password123','sha256'),'hex'), 'commercant')
ON CONFLICT DO NOTHING;

INSERT INTO commercants (utilisateur_id, nom_boutique, adresse, latitude, longitude)
SELECT id, 'Boutique Sophie', '12 rue de la Paix, Antananarivo', -18.9101, 47.5362
FROM utilisateurs WHERE email = 'commercant@test.com'
ON CONFLICT DO NOTHING;

INSERT INTO coupons (commercant_id, categorie_id, titre, description,
                     reduction, code_promo, date_debut, date_fin)
SELECT com.id, 1, '30% sur tous les plats',
  'Réduction de 30% sur le menu complet du lundi au vendredi',
  30, 'RESTO30', CURRENT_DATE, CURRENT_DATE + INTERVAL '30 days'
FROM commercants com JOIN utilisateurs u ON com.utilisateur_id = u.id
WHERE u.email = 'commercant@test.com'
ON CONFLICT DO NOTHING;

INSERT INTO coupons (commercant_id, categorie_id, titre, description,
                     reduction, code_promo, date_debut, date_fin)
SELECT com.id, 2, '20% sur la collection été',
  '20% de réduction sur toute la nouvelle collection',
  20, 'MODE20', CURRENT_DATE, CURRENT_DATE + INTERVAL '60 days'
FROM commercants com JOIN utilisateurs u ON com.utilisateur_id = u.id
WHERE u.email = 'commercant@test.com'
ON CONFLICT DO NOTHING;

CREATE INDEX IF NOT EXISTS idx_coupons_commercant ON coupons(commercant_id);
CREATE INDEX IF NOT EXISTS idx_coupons_categorie  ON coupons(categorie_id);
CREATE INDEX IF NOT EXISTS idx_favoris_user       ON favoris(utilisateur_id);
CREATE INDEX IF NOT EXISTS idx_utilisations_user  ON utilisations(utilisateur_id);

SELECT 'Base de données prête !' as message;