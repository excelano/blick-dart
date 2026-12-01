// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

/// Sign-in, the Microsoft Graph client, the domain model and the workday
/// logic behind Blick, with no Flutter dependency.
library;

export 'src/accounts/account.dart';
export 'src/accounts/account_list.dart';
export 'src/accounts/account_notifier.dart';
export 'src/accounts/daily_brief_schedule.dart';
export 'src/accounts/id_token.dart';
export 'src/accounts/merged_workday.dart';
export 'src/accounts/namespaced_store.dart';
export 'src/auth/auth_session.dart';
export 'src/auth/oauth.dart';
export 'src/auth/pkce.dart';
export 'src/auth/registration.dart';
export 'src/auth/token_store.dart';
export 'src/demo/demo_graph_api.dart';
export 'src/graph/filters.dart';
export 'src/graph/graph_api.dart';
export 'src/graph/graph_dates.dart';
export 'src/graph/graph_error.dart';
export 'src/graph/graph_http.dart';
export 'src/inbox/inbox.dart';
export 'src/inbox/inbox_state.dart';
export 'src/inbox/notifier.dart';
export 'src/inbox/nudge_scope.dart';
export 'src/inbox/undo.dart' show UndoableBulkAction;
export 'src/inbox/workday.dart';
export 'src/klartext/attachment.dart';
export 'src/klartext/email_link.dart';
export 'src/klartext/klartext.dart';
export 'src/klartext/options.dart';
export 'src/klartext/parsed_body.dart';
export 'src/klartext/tracking_pixel.dart';
export 'src/logic/app_time_formatting.dart';
export 'src/logic/automatic_presence.dart';
export 'src/logic/bogenzeit_calendar.dart';
export 'src/logic/bogenzeit_display.dart';
export 'src/logic/bogenzeit_reading.dart';
export 'src/logic/bogenzeit_solar.dart';
export 'src/logic/conflicts.dart';
export 'src/logic/daily_brief.dart';
export 'src/logic/email_address_validation.dart';
export 'src/logic/free_busy.dart';
export 'src/logic/key_value_store.dart';
export 'src/logic/local_time_zone.dart';
export 'src/logic/new_message_tracker.dart';
export 'src/logic/preferred_presence_store.dart';
export 'src/logic/presence.dart';
export 'src/logic/presence_style.dart';
export 'src/logic/recipient_suggest.dart';
export 'src/logic/relative_time.dart';
export 'src/logic/reminder_preset.dart';
export 'src/logic/solar_clock.dart';
export 'src/logic/starred_sender_store.dart';
export 'src/logic/subject_normalizer.dart';
export 'src/logic/wall_clock.dart';
export 'src/logic/working_hours.dart';
export 'src/model/chat.dart';
export 'src/model/email.dart';
export 'src/model/email_content.dart';
export 'src/model/inbox_item.dart';
export 'src/model/mail_folder.dart';
export 'src/model/meeting.dart';
export 'src/model/outgoing_attachment.dart';
export 'src/model/recipient.dart';
