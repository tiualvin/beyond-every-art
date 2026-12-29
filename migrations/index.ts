import * as migration_20260728_102927_initial from './20260728_102927_initial';
import * as migration_20260728_105928_add_mcp_api_keys from './20260728_105928_add_mcp_api_keys';
import * as migration_20260812_045137_add_media_ai_generated_and_upload_tool from './20260812_045137_add_media_ai_generated_and_upload_tool';
import * as migration_20260813_060733_add_apps_and_waitlist from './20260813_060733_add_apps_and_waitlist';
import * as migration_20260820_005134_add_oauth_clients_and_grants from './20260820_005134_add_oauth_clients_and_grants';
import * as migration_20260820_050554_add_oauth_replay_detection from './20260820_050554_add_oauth_replay_detection';
import * as migration_20260820_122559_add_upload_media_from_url_capability from './20260820_122559_add_upload_media_from_url_capability';
import * as migration_20260821_160357_relax_ghost_id_add_trash_and_og_size from './20260821_160357_relax_ghost_id_add_trash_and_og_size';
import * as migration_20260823_154928_add_noindex_to_posts_and_pages from './20260823_154928_add_noindex_to_posts_and_pages';
import * as migration_20260824_043611_add_signup_campaigns from './20260824_043611_add_signup_campaigns';
import * as migration_20260919_050651_add_media_credit_url from './20260919_050651_add_media_credit_url';
import * as migration_20260919_070509_add_mcp_publish_capability from './20260919_070509_add_mcp_publish_capability';
import * as migration_20260919_141233_add_newsletter_card_image from './20260919_141233_add_newsletter_card_image';
import * as migration_20260920_010521_add_rail_fallback from './20260920_010521_add_rail_fallback';
import * as migration_20260920_071458_add_review_state_and_authorship from './20260920_071458_add_review_state_and_authorship';
import * as migration_20260920_165520_add_homepage_global from './20260920_165520_add_homepage_global';
import * as migration_20260927_070848_add_password_reset_requested_at from './20260927_070848_add_password_reset_requested_at';
import * as migration_20260927_073635_add_media_object_key from './20260927_073635_add_media_object_key';
import * as migration_20260927_085527_add_article_version_capabilities from './20260927_085527_add_article_version_capabilities';
import * as migration_20260927_085810_add_restore_article_version_capability from './20260927_085810_add_restore_article_version_capability';
import * as migration_20260927_095529_add_set_key_facts_block_capability from './20260927_095529_add_set_key_facts_block_capability';
import * as migration_20260928_012336_add_set_faq_block_capability from './20260928_012336_add_set_faq_block_capability';
import * as migration_20260928_080021_add_set_table_block_capability from './20260928_080021_add_set_table_block_capability';
import * as migration_20261007_035208_add_publications from './20261007_035208_add_publications';
import * as migration_20261014_163920_add_publish_article_capability from './20261014_163920_add_publish_article_capability';
import * as migration_20261014_164402_add_editorial_status_capability from './20261014_164402_add_editorial_status_capability';
import * as migration_20261021_104023_add_publication_processing from './20261021_104023_add_publication_processing';
import * as migration_20261023_163131_add_legacy_html_capabilities from './20261023_163131_add_legacy_html_capabilities';
import * as migration_20261024_144445_add_convert_legacy_capability from './20261024_144445_add_convert_legacy_capability';
import * as migration_20261117_122510_add_localization from './20261117_122510_add_localization';
import * as migration_20261117_131427_add_translation_tool_capabilities from './20261117_131427_add_translation_tool_capabilities';
import * as migration_20261117_131831_add_drafted_at from './20261117_131831_add_drafted_at';
import * as migration_20261203_131631_add_native_image_tools from './20261203_131631_add_native_image_tools';
import * as migration_20261204_144348_add_locale_work_queue_capability from './20261204_144348_add_locale_work_queue_capability';
import * as migration_20261209_000735_add_locale_fr from './20261209_000735_add_locale_fr';
import * as migration_20261222_132433_app_support from './20261222_132433_app_support';
import * as migration_20261227_110005_affiliate_products from './20261227_110005_affiliate_products';

export const migrations = [
  {
    up: migration_20260728_102927_initial.up,
    down: migration_20260728_102927_initial.down,
    name: '20260728_102927_initial',
  },
  {
    up: migration_20260728_105928_add_mcp_api_keys.up,
    down: migration_20260728_105928_add_mcp_api_keys.down,
    name: '20260728_105928_add_mcp_api_keys',
  },
  {
    up: migration_20260812_045137_add_media_ai_generated_and_upload_tool.up,
    down: migration_20260812_045137_add_media_ai_generated_and_upload_tool.down,
    name: '20260812_045137_add_media_ai_generated_and_upload_tool',
  },
  {
    up: migration_20260813_060733_add_apps_and_waitlist.up,
    down: migration_20260813_060733_add_apps_and_waitlist.down,
    name: '20260813_060733_add_apps_and_waitlist',
  },
  {
    up: migration_20260820_005134_add_oauth_clients_and_grants.up,
    down: migration_20260820_005134_add_oauth_clients_and_grants.down,
    name: '20260820_005134_add_oauth_clients_and_grants',
  },
  {
    up: migration_20260820_050554_add_oauth_replay_detection.up,
    down: migration_20260820_050554_add_oauth_replay_detection.down,
    name: '20260820_050554_add_oauth_replay_detection',
  },
  {
    up: migration_20260820_122559_add_upload_media_from_url_capability.up,
    down: migration_20260820_122559_add_upload_media_from_url_capability.down,
    name: '20260820_122559_add_upload_media_from_url_capability',
  },
  {
    up: migration_20260821_160357_relax_ghost_id_add_trash_and_og_size.up,
    down: migration_20260821_160357_relax_ghost_id_add_trash_and_og_size.down,
    name: '20260821_160357_relax_ghost_id_add_trash_and_og_size',
  },
  {
    up: migration_20260823_154928_add_noindex_to_posts_and_pages.up,
    down: migration_20260823_154928_add_noindex_to_posts_and_pages.down,
    name: '20260823_154928_add_noindex_to_posts_and_pages',
  },
  {
    up: migration_20260824_043611_add_signup_campaigns.up,
    down: migration_20260824_043611_add_signup_campaigns.down,
    name: '20260824_043611_add_signup_campaigns',
  },
  {
    up: migration_20260919_050651_add_media_credit_url.up,
    down: migration_20260919_050651_add_media_credit_url.down,
    name: '20260919_050651_add_media_credit_url',
  },
  {
    up: migration_20260919_070509_add_mcp_publish_capability.up,
    down: migration_20260919_070509_add_mcp_publish_capability.down,
    name: '20260919_070509_add_mcp_publish_capability',
  },
  {
    up: migration_20260919_141233_add_newsletter_card_image.up,
    down: migration_20260919_141233_add_newsletter_card_image.down,
    name: '20260919_141233_add_newsletter_card_image',
  },
  {
    up: migration_20260920_010521_add_rail_fallback.up,
    down: migration_20260920_010521_add_rail_fallback.down,
    name: '20260920_010521_add_rail_fallback',
  },
  {
    up: migration_20260920_071458_add_review_state_and_authorship.up,
    down: migration_20260920_071458_add_review_state_and_authorship.down,
    name: '20260920_071458_add_review_state_and_authorship',
  },
  {
    up: migration_20260920_165520_add_homepage_global.up,
    down: migration_20260920_165520_add_homepage_global.down,
    name: '20260920_165520_add_homepage_global',
  },
  {
    up: migration_20260927_070848_add_password_reset_requested_at.up,
    down: migration_20260927_070848_add_password_reset_requested_at.down,
    name: '20260927_070848_add_password_reset_requested_at',
  },
  {
    up: migration_20260927_073635_add_media_object_key.up,
    down: migration_20260927_073635_add_media_object_key.down,
    name: '20260927_073635_add_media_object_key',
  },
  {
    up: migration_20260927_085527_add_article_version_capabilities.up,
    down: migration_20260927_085527_add_article_version_capabilities.down,
    name: '20260927_085527_add_article_version_capabilities',
  },
  {
    up: migration_20260927_085810_add_restore_article_version_capability.up,
    down: migration_20260927_085810_add_restore_article_version_capability.down,
    name: '20260927_085810_add_restore_article_version_capability',
  },
  {
    up: migration_20260927_095529_add_set_key_facts_block_capability.up,
    down: migration_20260927_095529_add_set_key_facts_block_capability.down,
    name: '20260927_095529_add_set_key_facts_block_capability',
  },
  {
    up: migration_20260928_012336_add_set_faq_block_capability.up,
    down: migration_20260928_012336_add_set_faq_block_capability.down,
    name: '20260928_012336_add_set_faq_block_capability',
  },
  {
    up: migration_20260928_080021_add_set_table_block_capability.up,
    down: migration_20260928_080021_add_set_table_block_capability.down,
    name: '20260928_080021_add_set_table_block_capability',
  },
  {
    up: migration_20261007_035208_add_publications.up,
    down: migration_20261007_035208_add_publications.down,
    name: '20261007_035208_add_publications',
  },
  {
    up: migration_20261014_163920_add_publish_article_capability.up,
    down: migration_20261014_163920_add_publish_article_capability.down,
    name: '20261014_163920_add_publish_article_capability',
  },
  {
    up: migration_20261014_164402_add_editorial_status_capability.up,
    down: migration_20261014_164402_add_editorial_status_capability.down,
    name: '20261014_164402_add_editorial_status_capability',
  },
  {
    up: migration_20261021_104023_add_publication_processing.up,
    down: migration_20261021_104023_add_publication_processing.down,
    name: '20261021_104023_add_publication_processing',
  },
  {
    up: migration_20261023_163131_add_legacy_html_capabilities.up,
    down: migration_20261023_163131_add_legacy_html_capabilities.down,
    name: '20261023_163131_add_legacy_html_capabilities',
  },
  {
    up: migration_20261024_144445_add_convert_legacy_capability.up,
    down: migration_20261024_144445_add_convert_legacy_capability.down,
    name: '20261024_144445_add_convert_legacy_capability',
  },
  {
    up: migration_20261117_122510_add_localization.up,
    down: migration_20261117_122510_add_localization.down,
    name: '20261117_122510_add_localization',
  },
  {
    up: migration_20261117_131427_add_translation_tool_capabilities.up,
    down: migration_20261117_131427_add_translation_tool_capabilities.down,
    name: '20261117_131427_add_translation_tool_capabilities',
  },
  {
    up: migration_20261117_131831_add_drafted_at.up,
    down: migration_20261117_131831_add_drafted_at.down,
    name: '20261117_131831_add_drafted_at',
  },
  {
    up: migration_20261203_131631_add_native_image_tools.up,
    down: migration_20261203_131631_add_native_image_tools.down,
    name: '20261203_131631_add_native_image_tools',
  },
  {
    up: migration_20261204_144348_add_locale_work_queue_capability.up,
    down: migration_20261204_144348_add_locale_work_queue_capability.down,
    name: '20261204_144348_add_locale_work_queue_capability',
  },
  {
    up: migration_20261209_000735_add_locale_fr.up,
    down: migration_20261209_000735_add_locale_fr.down,
    name: '20261209_000735_add_locale_fr',
  },
  {
    up: migration_20261222_132433_app_support.up,
    down: migration_20261222_132433_app_support.down,
    name: '20261222_132433_app_support',
  },
  {
    up: migration_20261227_110005_affiliate_products.up,
    down: migration_20261227_110005_affiliate_products.down,
    name: '20261227_110005_affiliate_products'
  },
];
