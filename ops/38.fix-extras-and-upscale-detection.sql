-- @operation: export
-- @entity: batch
-- @name: Harden Extras and Upscale detection
-- @description: Recognize technical markers without matching ordinary titles or release groups.

-- Do not interpret the episode title after SxxExx as an Extras marker.
-- Keep the season-pack path and also recognize Extras after the resolution.
-- Bare AI is only meaningful after the resolution; explicit AI markers can
-- also appear before it in the release's metadata.
WITH fragments AS (
  SELECT
    '[12]\d{3}' AS movie_year,
    'S\d{1,3}(?![ ._-]*E\d)' AS season,
    'S\d{1,3}[ ._-]*E\d{1,4}' AS episode,
    '\d{3,4}p' AS resolution,
    '(?:Extras?|Bonus|Deleted[ ._-]*Scenes?|Extended[ ._-]*Clips?|Special[ ._-]*Features?|Featurettes?)' AS extras,
    'AIUS|AI[ ._-]*(?:Enhanced|Upscaled?)|Topaz[ ._-]*Enhanced' AS ai_tags,
    'Up[ ._-]?scaled?|Re[ ._-]?graded?' AS upscale_tags,
    '(?:\.(?:mkv|mp4|m4v|avi|ts|rar|7z|part\d+))*$' AS file_end
), rules(name, anchor, marker) AS (
  SELECT 'Movie Extras', movie_year || '|' || resolution, extras FROM fragments
  UNION ALL
  SELECT 'TV Extras', season || '|' || resolution, extras FROM fragments
  UNION ALL
  SELECT 'Upscale', resolution, '(?:AI|' || ai_tags || '|' || upscale_tags || ')' FROM fragments
  UNION ALL
  SELECT 'AI Movie Upscale', movie_year, '(?:' || ai_tags || '|' || upscale_tags || ')' FROM fragments
  UNION ALL
  SELECT 'AI TV Upscale', season, '(?:' || ai_tags || '|' || upscale_tags || ')' FROM fragments
  UNION ALL
  SELECT 'AI TV Upscale', episode, '(?:' || ai_tags || ')' FROM fragments
), patterns AS (
  SELECT name, '(?i)(?:' || group_concat(
    '(?<![\p{L}\p{N}])(?:' || anchor || ')(?![\p{L}\p{N}]).*(?<![\p{L}\p{N}])'
    || '(?!(?<=-)' || marker || file_end || ')'
    || marker || '(?![\p{L}\p{N}])', '|'
  ) || ')' AS pattern
  FROM rules CROSS JOIN fragments
  GROUP BY name
)
UPDATE regular_expressions
SET pattern = (SELECT p.pattern FROM patterns p WHERE p.name = regular_expressions.name)
WHERE name IN (SELECT name FROM patterns);

-- Keep Extended Clips out of edition bonuses as well as in the Extras ban.
UPDATE regular_expressions
SET pattern = '(?i)(?<![\p{L}\p{N}])Extended[ ._-]*Clips?(?![\p{L}\p{N}])'
WHERE name = 'Extended Clip';
