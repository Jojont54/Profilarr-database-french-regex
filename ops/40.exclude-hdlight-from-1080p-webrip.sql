-- @operation: export
-- @entity: batch
-- @name: Exclude HDLight from generic 1080p WEBRip
-- @description: Prevent double scoring with the dedicated 1080p HDLight WEBRip format.

INSERT INTO custom_format_conditions (custom_format_name, name, type, arr_type, negate, required)
VALUES ('1080p WEBRip', 'Not HDLight', 'release_title', 'all', 1, 1)
ON CONFLICT (custom_format_name, name) DO NOTHING;

INSERT INTO condition_patterns (custom_format_name, condition_name, regular_expression_name)
VALUES ('1080p WEBRip', 'Not HDLight', 'HDLight')
ON CONFLICT (custom_format_name, condition_name) DO NOTHING;
