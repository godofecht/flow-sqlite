-- 125_alter_add_references.sql (issue #3): ALTER TABLE ADD COLUMN with a
-- REFERENCES clause. The constraint joins the table's foreign keys (newest
-- listed first by PRAGMA foreign_key_list) and is enforced like any other, and
-- the column is stored as written. With foreign keys on, a non-NULL DEFAULT is
-- refused when the table has rows.
PRAGMA foreign_keys = ON;
CREATE TABLE p(id INTEGER PRIMARY KEY, code TEXT UNIQUE);
INSERT INTO p VALUES (1,'a'),(2,'b');
CREATE TABLE c(id INTEGER PRIMARY KEY);
INSERT INTO c VALUES (1),(2);
ALTER TABLE c ADD COLUMN pid INT REFERENCES p(id);
SELECT * FROM c;
INSERT INTO c VALUES (3, 1);
INSERT INTO c VALUES (4, 9);
SELECT * FROM c ORDER BY id;
ALTER TABLE c ADD COLUMN pc TEXT REFERENCES p(code) ON DELETE SET NULL ON UPDATE CASCADE;
SELECT sql FROM sqlite_schema WHERE name = 'c';
PRAGMA foreign_key_list(c);
UPDATE p SET code = 'zz' WHERE id = 1;
INSERT INTO c VALUES (5, 1, 'b');
DELETE FROM p WHERE id = 2;
SELECT * FROM c ORDER BY id;
ALTER TABLE c ADD COLUMN d INT REFERENCES p(id) DEFAULT 1;
ALTER TABLE c ADD COLUMN e INT DEFAULT 1 REFERENCES p(id);
ALTER TABLE c ADD COLUMN f INT DEFAULT NULL REFERENCES p(id) ON DELETE CASCADE;
ALTER TABLE c ADD COLUMN g INT REFERENCES nosuch(x);
PRAGMA foreign_key_list(c);
SELECT sql FROM sqlite_schema WHERE name = 'c';
PRAGMA foreign_key_check;
ALTER TABLE c ADD COLUMN h INT CONSTRAINT fk1 REFERENCES p(id) DEFERRABLE INITIALLY DEFERRED;
PRAGMA foreign_key_list(c);
PRAGMA foreign_keys = OFF;
ALTER TABLE c ADD COLUMN i INT DEFAULT 4 REFERENCES p(id);
SELECT * FROM c;
PRAGMA foreign_keys = ON;
CREATE TABLE empty_child(id INTEGER PRIMARY KEY);
ALTER TABLE empty_child ADD COLUMN pid INT DEFAULT 5 REFERENCES p(id);
INSERT INTO empty_child(id) VALUES (1);
ALTER TABLE empty_child ADD COLUMN q INT DEFAULT 5 REFERENCES p(id);
ALTER TABLE empty_child ADD COLUMN r INT DEFAULT NULL REFERENCES p(id);
ALTER TABLE empty_child ADD COLUMN s INT NOT NULL DEFAULT NULL REFERENCES p(id);
ALTER TABLE empty_child ADD COLUMN t INT REFERENCES p(id) ON DELETE FOO;
ALTER TABLE empty_child ADD COLUMN u INT REFERENCES p(code,id);
SELECT sql FROM sqlite_schema WHERE name = 'empty_child';
PRAGMA foreign_key_list(empty_child);
