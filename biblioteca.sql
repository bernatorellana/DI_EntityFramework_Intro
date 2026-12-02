-- =====================================================================
--  biblioteca.sql
--  Base de dades d'exemple per al tutorial d'Entity Framework Core
--  (part Database First). MySQL 8.0.16 o superior (per als CHECK).
--
--  Es pot tornar a executar tantes vegades com calgui: esborra i
--  recrea la BD, de manera que també serveix per "reiniciar" les
--  dades després de fer proves d'insert/update/delete.
--
--  ISBN i socis són ficticis.
-- =====================================================================


CREATE DATABASE biblioteca
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

USE biblioteca;

-- ---------------------------------------------------------------------
-- Usuari de l'aplicació (no fem servir root des del codi)
--   biblioteca     -> Database First
--   biblioteca_cf  -> Code First (la crearà EF amb les migracions)
-- ---------------------------------------------------------------------
CREATE USER IF NOT EXISTS 'biblio_app'@'localhost' IDENTIFIED BY 'biblio_pwd';
GRANT ALL PRIVILEGES ON biblioteca.*    TO 'biblio_app'@'localhost';
GRANT ALL PRIVILEGES ON biblioteca_cf.* TO 'biblio_app'@'localhost';
FLUSH PRIVILEGES;

-- ---------------------------------------------------------------------
-- Taules
-- ---------------------------------------------------------------------

CREATE TABLE autor (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    nom             VARCHAR(100) NOT NULL,
    cognoms         VARCHAR(150) NOT NULL,
    nacionalitat    VARCHAR(50)  NULL,
    any_naixement   INT          NULL
);

CREATE TABLE llibre (
    id                     INT AUTO_INCREMENT PRIMARY KEY,
    isbn                   VARCHAR(17)  NOT NULL,
    titol                  VARCHAR(200) NOT NULL,
    any_publicacio         INT          NULL,
    genere                 VARCHAR(50)  NOT NULL,
    exemplars_totals       INT          NOT NULL,
    exemplars_disponibles  INT          NOT NULL,
    CONSTRAINT uq_llibre_isbn UNIQUE (isbn),
    CONSTRAINT chk_llibre_exemplars
        CHECK (exemplars_disponibles BETWEEN 0 AND exemplars_totals)
);

-- Relació N-M llibre <-> autor.
-- Només conté les dues FK (i la PK composta): EF la convertirà en una
-- relació "many-to-many" directa, sense classe intermèdia.
CREATE TABLE llibre_autor (
    llibre_id  INT NOT NULL,
    autor_id   INT NOT NULL,
    PRIMARY KEY (llibre_id, autor_id),
    CONSTRAINT fk_la_llibre FOREIGN KEY (llibre_id)
        REFERENCES llibre(id) ON DELETE CASCADE,
    CONSTRAINT fk_la_autor  FOREIGN KEY (autor_id)
        REFERENCES autor(id)  ON DELETE CASCADE
);

CREATE TABLE soci (
    id          INT AUTO_INCREMENT PRIMARY KEY,
    num_carnet  VARCHAR(10)  NOT NULL,
    nom         VARCHAR(100) NOT NULL,
    cognoms     VARCHAR(150) NOT NULL,
    email       VARCHAR(150) NULL,
    data_alta   DATETIME     NOT NULL,
    CONSTRAINT uq_soci_carnet UNIQUE (num_carnet)
);

-- Relacions 1-N: un llibre té molts préstecs, un soci té molts préstecs.
-- ON DELETE RESTRICT: no es pot esborrar un llibre o un soci amb historial.
CREATE TABLE prestec (
    id            INT AUTO_INCREMENT PRIMARY KEY,
    llibre_id     INT      NOT NULL,
    soci_id       INT      NOT NULL,
    data_prestec  DATETIME NOT NULL,
    data_limit    DATETIME NOT NULL,
    data_retorn   DATETIME NULL,       -- NULL = préstec actiu
    CONSTRAINT fk_prestec_llibre FOREIGN KEY (llibre_id)
        REFERENCES llibre(id) ON DELETE RESTRICT,
    CONSTRAINT fk_prestec_soci   FOREIGN KEY (soci_id)
        REFERENCES soci(id)   ON DELETE RESTRICT
);

-- ---------------------------------------------------------------------
-- Dades
-- ---------------------------------------------------------------------

INSERT INTO autor (id, nom, cognoms, nacionalitat, any_naixement) VALUES
 (1, 'Mercè',     'Rodoreda', 'Catalana',     1908),
 (2, 'Jaume',     'Cabré',    'Catalana',     1947),
 (3, 'Ursula K.', 'Le Guin',  'Estatunidenca',1929),
 (4, 'Isaac',     'Asimov',   'Estatunidenca',1920),
 (5, 'Terry',     'Pratchett','Britànica',    1948),
 (6, 'Neil',      'Gaiman',   'Britànica',    1960),
 (7, 'Montserrat','Roig',     'Catalana',     1946);   -- sense llibres (per al LEFT JOIN)

-- exemplars_disponibles = exemplars_totals - préstecs actius
INSERT INTO llibre (id, isbn, titol, any_publicacio, genere, exemplars_totals, exemplars_disponibles) VALUES
 (1, '978-0-0000-0001-1', 'La plaça del Diamant', 1962, 'Novel·la',       3, 2),
 (2, '978-0-0000-0002-2', 'Jo confesso',          2011, 'Novel·la',       2, 2),
 (3, '978-0-0000-0003-3', 'Les veus del Pamano',  2004, 'Novel·la',       1, 0),
 (4, '978-0-0000-0004-4', 'Un mag de Terramar',   1968, 'Fantasia',       2, 1),
 (5, '978-0-0000-0005-5', 'Els desposseïts',      1974, 'Ciència-ficció', 1, 1),
 (6, '978-0-0000-0006-6', 'Jo, robot',            1950, 'Ciència-ficció', 2, 1),
 (7, '978-0-0000-0007-7', 'Fundació',             1951, 'Ciència-ficció', 2, 2),
 (8, '978-0-0000-0008-8', 'Bons auguris',         1990, 'Fantasia',       1, 1),
 (9, '978-0-0000-0009-9', 'Mort',                 1987, 'Fantasia',       1, 1);

INSERT INTO llibre_autor (llibre_id, autor_id) VALUES
 (1, 1), (2, 2), (3, 2), (4, 3), (5, 3), (6, 4), (7, 4),
 (8, 5), (8, 6),                                       -- llibre amb dos autors
 (9, 5);

INSERT INTO soci (id, num_carnet, nom, cognoms, email, data_alta) VALUES
 (1, 'S0001', 'Laia',  'Puig Serra',   'laia@example.com',  '2025-09-15 10:00:00'),
 (2, 'S0002', 'Marc',  'Vidal Roca',   'marc@example.com',  '2025-10-01 17:30:00'),
 (3, 'S0003', 'Núria', 'Ferrer Soler', NULL,                '2026-01-20 12:15:00'),
 (4, 'S0004', 'Pau',   'Mas Costa',    'pau@example.com',   '2026-03-03 09:45:00'); -- sense préstecs

INSERT INTO prestec (id, llibre_id, soci_id, data_prestec, data_limit, data_retorn) VALUES
 (1, 1, 1, '2026-10-01 11:00:00', '2026-10-22 23:59:59', '2026-10-20 18:00:00'),
 (2, 4, 1, '2026-11-20 16:00:00', '2026-12-11 23:59:59', NULL),
 (3, 3, 2, '2026-11-02 10:30:00', '2026-11-23 23:59:59', NULL),  -- vençut
 (4, 6, 3, '2026-11-15 12:00:00', '2026-12-06 23:59:59', NULL),
 (5, 8, 2, '2026-09-10 17:00:00', '2026-10-01 23:59:59', '2026-09-28 19:00:00'),
 (6, 1, 3, '2026-11-25 18:30:00', '2026-12-16 23:59:59', NULL);
