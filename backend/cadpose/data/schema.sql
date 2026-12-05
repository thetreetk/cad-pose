-- cadpose database (SQLite). Plain idea:
-- equipment has ports, assemblies connect to ports, assemblies are made of
-- parts, parts have costs, price rules turn cost into sell price, and a
-- project ties it together.

PRAGMA foreign_keys = ON;

CREATE TABLE parts (
  part_id      INTEGER PRIMARY KEY,
  sku          TEXT NOT NULL UNIQUE,      -- your own or the vendor's number
  name         TEXT NOT NULL,
  category     TEXT NOT NULL,             -- links to price_rules.category
  unit         TEXT NOT NULL DEFAULT 'each',
  cost         TEXT NOT NULL,             -- decimal as text, e.g. "12.40"
  cad_file     TEXT                       -- path or URL to a STEP/glTF model
);

-- A connection on a part or a piece of equipment. Joints are checked on these.
CREATE TABLE ports (
  port_id      INTEGER PRIMARY KEY,
  part_id      INTEGER REFERENCES parts(part_id) ON DELETE CASCADE,
  equip_id     INTEGER REFERENCES equipment(equip_id) ON DELETE CASCADE,
  name         TEXT NOT NULL,             -- e.g. "inlet", "run A"
  size         TEXT NOT NULL,             -- nominal size, e.g. "1/2"
  thread       TEXT NOT NULL,             -- e.g. "NPT", "BSPP", "press"
  gender       TEXT NOT NULL CHECK (gender IN ('male', 'female', 'none')),
  CHECK ((part_id IS NULL) <> (equip_id IS NULL))
);

-- Things you install around (machines, tanks). Not priced here.
CREATE TABLE equipment (
  equip_id     INTEGER PRIMARY KEY,
  model        TEXT NOT NULL,
  kind         TEXT NOT NULL,
  cad_file     TEXT
);

-- A build you repeat: a piped-up unit that can be multiplied and snapped.
CREATE TABLE assemblies (
  assembly_id  INTEGER PRIMARY KEY,
  name         TEXT NOT NULL,
  labor_hours  TEXT NOT NULL DEFAULT '0'
);

CREATE TABLE assembly_items (
  assembly_id  INTEGER NOT NULL REFERENCES assemblies(assembly_id) ON DELETE CASCADE,
  part_id      INTEGER NOT NULL REFERENCES parts(part_id),
  qty          TEXT NOT NULL,
  PRIMARY KEY (assembly_id, part_id)
);

-- Sell price = cost * (1 + markup). One row per part category.
CREATE TABLE price_rules (
  category     TEXT PRIMARY KEY,
  markup       TEXT NOT NULL              -- fraction, e.g. "0.25" = 25 %
);

CREATE TABLE settings (
  key          TEXT PRIMARY KEY,
  value        TEXT NOT NULL
);

CREATE TABLE projects (
  project_id   INTEGER PRIMARY KEY,
  name         TEXT NOT NULL,
  created      TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE project_lines (
  line_id      INTEGER PRIMARY KEY,
  project_id   INTEGER NOT NULL REFERENCES projects(project_id) ON DELETE CASCADE,
  assembly_id  INTEGER REFERENCES assemblies(assembly_id),
  part_id      INTEGER REFERENCES parts(part_id),
  qty          TEXT NOT NULL,
  CHECK ((assembly_id IS NULL) <> (part_id IS NULL))
);
