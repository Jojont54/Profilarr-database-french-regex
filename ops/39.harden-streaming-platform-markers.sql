-- @operation: export
-- @entity: batch
-- @name: Harden streaming platform markers
-- @description: Identify platform tags at grab and after renaming, preserving WEB-DL and WEBRip source conditions.

-- Require a technical prefix and a WEB marker at grab. Never treat the
-- release group MAX, or the MAX part of HBO MAX, as the Max platform.
WITH context(prefix, web) AS (
  VALUES (
    '(?<![\p{L}\p{N}])(?:[12]\d{3}|S\d{1,3}(?:[._-]?E\d{1,4})?|\d{3,4}p)(?![\p{L}\p{N}])[\])]?'
    || '(?:[ ._&+-]+(?:\d{3,4}p|MULTI\d*|VOSTFR|TRUE[ ._-]?FR(?:ENCH)?|VF(?:F|I|Q|B)?2?|VO[FQ]?|FR(?:A|E|ENCH)?|EN(?:G)?|DE|GER|ES|SPA|IT|ITA|JA|JPN|DV|HDR(?:10\+?)?|SDR|HYBRID|PROPER|REPACK\d?))*[ ._-]+',
    'WEB(?:[ ._-]?(?:DL|RIP))?(?![\p{L}\p{N}])'
  )
), platforms(name, marker) AS (
  VALUES
    ('Max', '(?<!HBO[ ._-]+)MAX'),
    ('HBO Max', '(?:HBO[ ._-]*MAX|HMAX|HBOM)'),
    ('HBO', 'HBO'),
    ('iTunes', 'iT(?:unes)?'),
    ('BBC iPlayer', 'iP(?:layer)?'),
    ('Google TV', 'PLAY'),
    ('Now', 'NOW'),
    ('Showtime', 'SHO(?:WTIME)?'),
    ('Stan', 'STAN')
), raw_patterns AS (
  SELECT name, '(?i)(?:' || prefix || marker || '(?='
    || CASE WHEN name = 'BBC iPlayer' THEN '(?:[ ._-]+\d{3,4}p)?' ELSE '' END
    || '[ ._-]+' || web || ')'
    || CASE WHEN name = 'HBO Max'
       THEN '|' || prefix || web || '[ ._]+(?:HMAX|HBOM)(?![\p{L}\p{N}])'
         || '|' || prefix || '(?:HMAX|HBOM)(?=[ ._-]+\d{3,4}p[ ._-]+' || web || ')'
       ELSE '' END
    || ')' AS pattern
  FROM platforms CROSS JOIN context
)
UPDATE regular_expressions
SET pattern = (SELECT p.pattern FROM raw_patterns p WHERE p.name = regular_expressions.name)
WHERE name IN (SELECT name FROM raw_patterns);

-- {[Custom Formats]} is a list of tags next to [Quality Full]. Restrict the
-- block to known labels so a bracketed title like [Mad Max Fury] cannot match.
-- The quality can also be inside the block in older naming schemes.
WITH rename_markers(name, tag, exclude_hbo_family) AS (
  VALUES
    ('Max Rename', 'MAX', 1),
    ('HBO Max Rename', '(?:HMAX|HBOM|HBO[ ._-]+MAX)', 0),
    ('HBO Rename', 'HBO', 1),
    ('iTunes Rename', 'iT', 0),
    ('BBC iPlayer Rename', 'iP', 0),
    ('Google TV Rename', 'PLAY', 0),
    ('Now Rename', 'NOW', 0),
    ('Showtime Rename', 'SHO', 0),
    ('Stan Rename', 'STAN', 0)
), labels AS (
  SELECT name FROM custom_formats
  WHERE include_in_rename = 1
    AND name <> ''
    AND name NOT GLOB '*[^A-Za-z0-9]*'
  ORDER BY name
), rename_context AS (
  SELECT name, tag,
    '(?:' || (SELECT group_concat(l.name, '|') FROM labels l
      WHERE exclude_hbo_family = 0 OR l.name NOT IN ('HBO', 'HMAX', 'MAX'))
    || '|WEB[ ._-]?(?:DL|RIP)|\d{3,4}p|HDR(?:10\+?)?|DV|SDR|IMAX)' AS other_tag,
    'WEB[ ._-]?(?:DL|RIP)[ ._-]+\d{3,4}p' AS quality
  FROM rename_markers
)
INSERT INTO regular_expressions (name, pattern, description)
SELECT name, '(?i)\[(?=[^\[\]\r\n]*\][ ._-]*\[' || quality || '\]'
  || '|[^\[\]\r\n]*(?<![\p{L}\p{N}])(?:' || quality
  || '|\d{3,4}p[ ._-]+WEB[ ._-]?(?:DL|RIP))(?![\p{L}\p{N}]))'
  || '(?:' || other_tag || '[ ._-]+)*' || tag
  || '(?:[ ._-]+' || other_tag || ')*\]',
  'Matches a persisted streaming label in a WEB quality block.'
FROM rename_context
WHERE 1
ON CONFLICT (name) DO UPDATE SET pattern = excluded.pattern;

-- The title and rename rules must remain alternatives, not requirements
-- that would suppress one another. Keep the existing source conditions.
UPDATE custom_format_conditions
SET required = 0
WHERE type = 'release_title' AND (custom_format_name, name) IN (
  ('HMAX', 'HMAX Regex'),
  ('iP', 'iP Regex'),
  ('iTunes Enhancement', 'iT')
);

INSERT INTO custom_format_conditions (custom_format_name, name, type, arr_type, negate, required)
VALUES
  ('HMAX', 'HMAX Rename Regex', 'release_title', 'all', 0, 0),
  ('iP', 'iP Rename Regex', 'release_title', 'all', 0, 0),
  ('HBO Max Enhancement', 'HMAX Rename', 'release_title', 'all', 0, 0),
  ('HBO Max Enhancement', 'MAX Rename', 'release_title', 'all', 0, 0),
  ('iTunes Enhancement', 'iT Rename', 'release_title', 'all', 0, 0)
ON CONFLICT (custom_format_name, name) DO NOTHING;

INSERT INTO condition_patterns (custom_format_name, condition_name, regular_expression_name)
VALUES
  ('HMAX', 'HMAX Rename Regex', 'HBO Max Rename'),
  ('iP', 'iP Rename Regex', 'BBC iPlayer Rename'),
  ('HBO Max Enhancement', 'HMAX Rename', 'HBO Max Rename'),
  ('HBO Max Enhancement', 'MAX Rename', 'Max Rename'),
  ('iTunes Enhancement', 'iT Rename', 'iTunes Rename')
ON CONFLICT (custom_format_name, condition_name) DO NOTHING;
