/// Friend games over the internet: guests, invites and live games. The protocol is in docs/PROTOCOL.md.
library;

export 'src/online_api.dart' show CreatedInvite, InvitePreview, OnlineApi, OnlineIdentity, inviteCodeOf, readInviteCode;
export 'src/online_error.dart';
export 'src/online_game.dart' show OnlineGame, OnlineTimings;
export 'src/online_state.dart' hide GameSnapshotReader;
export 'src/presets.dart';
