-- 117_fk_pragmas.sql (issue #3): PRAGMA foreign_key_list and PRAGMA
-- foreign_key_check. foreign_key_list numbers constraints from the last
-- declared (id 0), prints the parent as written, leaves `to` empty when
-- REFERENCES named no columns, and reports match as NONE.
-- foreign_key_check lists (table, rowid, parent, fkid) per violating row in
-- rowid then id order, with or without enforcement, treats a missing parent
-- table as violated by every non-NULL row, and gives a NULL rowid for a
-- WITHOUT ROWID table. Only per-table checks are used here: the order of
-- tables in the whole-schema form follows sqlite's internal hash.
CREATE TABLE p(id INTEGER PRIMARY KEY, a, b, UNIQUE(a, b));
CREATE TABLE q(k PRIMARY KEY) WITHOUT ROWID;
CREATE TABLE c(x REFERENCES p, y, z, w REFERENCES q(k) ON UPDATE SET DEFAULT MATCH FULL, FOREIGN KEY(y, z) REFERENCES P(a, b) ON DELETE SET NULL DEFERRABLE INITIALLY DEFERRED, FOREIGN KEY(z) REFERENCES missing(m));
CREATE TABLE acts(a REFERENCES p ON DELETE CASCADE ON UPDATE RESTRICT, b REFERENCES p(id) ON DELETE SET DEFAULT ON UPDATE SET NULL, c REFERENCES p ON DELETE NO ACTION ON UPDATE CASCADE);
CREATE TABLE self(id INTEGER PRIMARY KEY, parent INT REFERENCES self(id) ON DELETE CASCADE);
CREATE TABLE wr(a PRIMARY KEY, b REFERENCES p) WITHOUT ROWID;
PRAGMA foreign_key_list(c);
PRAGMA foreign_key_list('acts');
PRAGMA main.foreign_key_list(self);
PRAGMA foreign_key_list(wr);
PRAGMA foreign_key_list(p);
PRAGMA foreign_key_list(nosuch);
PRAGMA foreign_keys;
INSERT INTO q VALUES ('k');
INSERT INTO c VALUES (1, 2, 3, 4), (NULL, 2, NULL, NULL), (5, NULL, 6, 'k');
INSERT INTO acts VALUES (1, 2, 3), (NULL, NULL, NULL);
INSERT INTO self VALUES (1, NULL), (2, 1), (3, 9), (4, 4);
INSERT INTO wr VALUES ('x', 99), ('y', NULL);
PRAGMA foreign_key_check(c);
PRAGMA foreign_key_check(acts);
PRAGMA foreign_key_check(self);
PRAGMA foreign_key_check(wr);
PRAGMA foreign_key_check(p);
PRAGMA foreign_key_check(nosuch);
INSERT INTO p VALUES (1, 2, 3), (5, 7, 8), (99, NULL, NULL);
PRAGMA foreign_key_check(c);
PRAGMA foreign_key_check(acts);
PRAGMA foreign_key_check(wr);
-- the check does not depend on enforcement
PRAGMA foreign_keys = ON;
PRAGMA foreign_key_check(acts);
PRAGMA foreign_key_check(self);
INSERT INTO p VALUES (2, 20, 21), (3, 30, 31);
PRAGMA foreign_key_check(acts);
-- a parent key that is not PRIMARY KEY or UNIQUE is an error
CREATE TABLE mism(x REFERENCES p(a));
PRAGMA foreign_keys = OFF;
INSERT INTO mism VALUES (2);
PRAGMA foreign_key_list(mism);
PRAGMA foreign_key_check(mism);
