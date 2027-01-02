// FluxerPlayer: Textos propios (español / inglés).

import 'package:flutter/widgets.dart';

import '../preference/preference_constants.dart';
import 'platforms/fluxer_platform.dart';
import 'universes/fluxer_universes.dart';

class FluxerStrings {
  FluxerStrings._(this._es);

  final bool _es;

  static FluxerStrings of(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context);
    return FluxerStrings._(locale?.languageCode == 'es');
  }

  static FluxerStrings forLanguage(String languageCode) => FluxerStrings._(languageCode.startsWith('es'));

  String _t(String es, String en) => _es ? es : en;

  /// Para los catálogos con muchos nombres (fluxer_theme_catalog.dart).
  String t(String es, String en) => _t(es, en);

  // Ver en grupo.
  String get group => _t('Ver en grupo', 'Watch together');
  String get groupJoinCode => _t('Unirme con un código', 'Join with a code');
  String get groupJoinShort => _t('Unirme', 'Join');
  String get groupJoinCodeHint => _t('Los 6 números que te han pasado', 'The 6 digits you were given');
  String get groupCreate => _t('Crear sala', 'Create room');
  String get groupCreateHint => _t('Eliges qué ver e invitas a quien quieras', 'Pick something and invite anyone you like');
  String get groupBack => _t('Volver a tu sala', 'Back to your room');
  String get groupPublicRooms => _t('Salas públicas', 'Public rooms');
  String get groupMyRooms => _t('Tus salas', 'Your rooms');
  String get groupNoRooms => _t('Ahora no hay ninguna. Aquí saldrán cuando haya.', 'None right now. They will show up here.');
  String get groupWaiting => _t('Esperando', 'Waiting');
  String groupPlaying(String time) => _t('En marcha · $time', 'Playing · $time');
  String get groupFull => _t('Llena', 'Full');
  String groupCount(int count, int max) => _t('$count de $max', '$count of $max');
  String groupPeople(int count, int max) => _t('$count de $max personas', '$count of $max people');
  String groupEpisode(int season, int episode) => _t('T$season E$episode', 'S$season E$episode');
  String get groupWriteCode => _t('Escribe los 6 números de la sala', 'Enter the 6 digits of the room');
  String get groupLinkHint => _t(
      '¿Te han mandado un enlace? Ábrelo en el móvil y pulsa «Ver en la tele»: entrarás aquí sin escribir nada.',
      'Got a link? Open it on your phone and press "Watch on TV": you will join here without typing.');
  String get groupErase => _t('Borrar', 'Delete');
  String get groupEnter => _t('Entrar en la sala', 'Join the room');
  String get groupHere => _t('Verla en este móvil', 'Watch on this phone');
  String get groupOnTv => _t('Ver en la tele', 'Watch on TV');
  String get groupOtherCode => _t('Escribir otro código', 'Enter another code');
  String get groupWhichTv => _t('¿En qué aparato?', 'On which device?');
  String get groupNoTv => _t('Abre FluxerPlayer en la tele, con tu cuenta, y vuelve a probar.', 'Open FluxerPlayer on your TV, with your account, and try again.');
  String groupSent(String device) => _t('Listo: sigue en $device', 'Done: carry on at $device');
  String groupSentSlow(String device) => _t('$device no ha entrado. Mira si tiene FluxerPlayer abierto.', '$device did not join. Check that FluxerPlayer is open there.');
  String groupHost(String name) => _t('Anfitrión: $name', 'Host: $name');
  String get groupPick => _t('¿Qué queréis ver?', 'What will you watch?');
  String get groupPickShort => _t('Elegir qué ver', 'Choose what to watch');
  String get groupChange => _t('Cambiar', 'Change');
  String get groupLatest => _t('Lo último añadido', 'Recently added');
  String get groupSearchHint => _t('Buscar una película o serie', 'Search for a movie or show');
  String get groupNothingFound => _t('No hay nada con ese nombre.', 'Nothing found with that name.');
  String get groupName => _t('Nombre de la sala', 'Room name');
  String get groupNameNone => _t('Sala con tu nombre', 'Room with your name');
  String get groupSave => _t('Guardar', 'Save');
  String get groupWho => _t('¿Quién puede entrar?', 'Who can join?');
  String get groupPrivate => _t('Privada', 'Private');
  String get groupPrivateHint => _t('Solo entra quien tenga el código o el enlace', 'Only people with the code or the link');
  String get groupPublic => _t('Pública', 'Public');
  String get groupPublicHint => _t('Sale en la lista de «Ver en grupo» para todos', 'Everyone sees it in "Watch together"');
  String get groupOthersPause => _t('Los demás pueden pausar', 'Others can pause');
  String get groupOthersPauseHint => _t('Si no, solo tú', 'If not, only you');
  String get groupRoom => _t('Tu sala', 'Your room');
  String get groupPrivateRoom => _t('Sala privada', 'Private room');
  String get groupPublicRoom => _t('Sala pública', 'Public room');
  String get groupCode => _t('Código de la sala', 'Room code');
  String get groupScan => _t('O escanea para mandar la invitación desde el móvil', 'Or scan to send the invitation from your phone');
  String get groupInvite => _t('Invitar', 'Invite');
  String get groupCopyLink => _t('Copiar el enlace', 'Copy the link');
  String get groupCopied => _t('Enlace copiado', 'Link copied');
  String groupInviteText(String title) =>
      title.isEmpty ? _t('Te invito a ver algo juntos en FluxerPlayer', 'Join me to watch something together on FluxerPlayer') : _t('Te invito a ver «$title» juntos en FluxerPlayer', 'Join me to watch "$title" together on FluxerPlayer');
  String get groupStart => _t('Empezar para todos', 'Start for everyone');
  String get groupWaitHost => _t('Empezará cuando el anfitrión quiera', 'It starts when the host is ready');
  String get groupWatch => _t('Volver al vídeo', 'Back to the video');
  String get groupStop => _t('Parar para todos', 'Stop for everyone');
  String get groupClose => _t('Cerrar sala', 'Close room');
  String get groupCloseAsk => _t('Se cerrará para todos.', 'It will close for everyone.');
  String get groupLeave => _t('Salir de la sala', 'Leave the room');
  String get groupMakeHost => _t('Hacer anfitrión', 'Make host');
  String get groupRemove => _t('Sacar de la sala', 'Remove from the room');
  String get groupReconnecting => _t('Sin conexión con la sala. Volviendo a entrar…', 'Lost the room. Joining again…');
  String get groupReactions => _t('Reacciona', 'React');
  String groupStatus({required bool host, required bool connected, required bool playing, String? status}) {
    if (!connected) return _t('Sin conexión', 'Offline');
    if (host && !playing) return _t('Anfitrión', 'Host');
    final state = switch (status) {
      'joining' || null => playing ? _t('Cargando…', 'Loading…') : _t('Entrando…', 'Joining…'),
      'catching_up' => _t('Poniéndose al día', 'Catching up'),
      'not_watching' => _t('No lo está viendo', 'Not watching'),
      'in_sync' => _t('Viéndolo', 'Watching'),
      _ => playing ? _t('Cargado', 'Loaded') : _t('En la sala', 'In the room'),
    };
    return host ? _t('Anfitrión · $state', 'Host · $state') : state;
  }

  String groupEnded(String reason) => reason == 'removed' ? _t('El anfitrión te ha sacado de la sala', 'The host removed you from the room') : _t('La sala se ha cerrado', 'The room has closed');
  String groupError(String? code) => switch (code) {
        'not_found' => _t('No hay ninguna sala con ese código. Puede que ya se haya cerrado.', 'There is no room with that code. It may have closed.'),
        'full' => _t('La sala está llena', 'The room is full'),
        'removed' => _t('El anfitrión te ha sacado de esa sala', 'The host removed you from that room'),
        'no_access' => _t('Con tu suscripción no puedes ver ese título', 'Your subscription does not include that title'),
        'disabled' => _t('«Ver en grupo» todavía no está disponible en tu cuenta', '"Watch together" is not available on your account yet'),
        'public_forbidden' => _t('No puedes crear salas públicas', 'You cannot create public rooms'),
        'not_host' => _t('Eso solo puede hacerlo el anfitrión', 'Only the host can do that'),
        'no_content' => _t('Primero elige qué ver', 'Choose what to watch first'),
        'device_offline' => groupNoTv,
        'too_many' => _t('Demasiados intentos. Espera un minuto.', 'Too many tries. Wait a minute.'),
        'no_episode' => _t('Esa serie no tiene episodios que ver', 'That show has no episodes to watch'),
        _ => _t('No se ha podido. Revisa la conexión y prueba otra vez.', 'It did not work. Check your connection and try again.'),
      };
  String groupPaused(String name) => _t('$name ha pausado', '$name paused');
  String groupResumed(String name) => _t('$name ha seguido', '$name resumed');
  String groupSkipped(String name, String time) => _t('$name ha ido a $time', '$name went to $time');
  String groupJoined(String name) => _t('$name ha entrado', '$name joined');
  String groupLeft(String name) => _t('$name ha salido', '$name left');
  String get groupYouHost => _t('Ahora eres el anfitrión', 'You are the host now');
  String groupNewHost(String name) => _t('$name es ahora el anfitrión', '$name is the host now');
  String get groupCanPause => _t('Ahora todos pueden pausar', 'Everyone can pause now');
  String get groupCannotPause => _t('Ahora solo pausa el anfitrión', 'Only the host can pause now');
  String groupSwitched(String name, String title) => _t('$name ha puesto «$title»', '$name put on "$title"');
  String get groupReconnected => _t('De vuelta en la sala', 'Back in the room');
  String get groupHostOnly => _t('Solo lo controla el anfitrión', 'Only the host controls it');
  String groupWaitingFor(String name) => _t('Esperando a $name', 'Waiting for $name');
  String groupWaitingForCount(int n) => n == 0 ? _t('Todo listo', 'All set') : _t('Esperando a $n personas', 'Waiting for $n people');
  String groupAnyway(int seconds) => _t('Empieza de todos modos en $seconds s', 'Starting anyway in $seconds s');
  String get groupTogether => _t('Empezáis a la vez', 'Starting together');

  // Documentos (PDF) de la ficha.
  String documentsCategory(String category) => switch (category) {
        'books' => _t('Libros', 'Books'),
        'art' => _t('Arte', 'Art'),
        _ => _t('Otros documentos', 'Other documents'),
      };
  String get documentNotFound => _t('Este documento ya no está disponible.', 'This document is no longer available.');
  String get documentLoadFailed => _t('No se ha podido abrir el documento.', 'The document could not be opened.');
  String get documentRetry => _t('Reintentar', 'Retry');
  String documentPage(int page, int total) => _t('Página $page de $total', 'Page $page of $total');
  String get documentsFilter => _t('Con PDF', 'With PDF');

  // Ajustes de audio.
  String get ac3At44100Title => _t('AC3 a 44,1 kHz directo a los altavoces', 'AC3 at 44.1 kHz straight to the speakers');
  String get ac3At44100Description => _t(
        'Solo si tus altavoces lo admiten. Si algún título se oye a destiempo o no se oye, apágalo.',
        'Only if your speakers support it. If a title sounds out of sync or silent, turn it off.',
      );

  // Pantalla de carga: servidores.
  String get serverConnecting => _t('conectando…', 'connecting…');
  String get serverReady => _t('listo', 'ready');
  String get serverUnavailable => _t('no disponible', 'unavailable');
  String get startupHubRows => _t('Recibiendo tu Inicio…', 'Getting your Home…');
  String get startupHomeRows => _t('Preparando las filas…', 'Preparing rows…');
  String get startupHome => _t('Cargando Inicio…', 'Loading Home…');
  String startupRowReady(String title) => _t('$title: lista', '$title: ready');
  String get startupFeaturedReady => _t('Destacados: listos', 'Featured: ready');
  String startupThemeReady(String name) => _t('Tema $name: listo', 'Theme $name: ready');
  String get startupHomeReady => _t('Inicio listo', 'Home ready');
  String startupCovers(int done, int total) => _t('Carátulas: $done de $total', 'Artwork: $done of $total');
  String get startupCoversReady => _t('Carátulas: listas', 'Artwork: ready');
  String get startupOpening => _t('Abriendo Inicio…', 'Opening Home…');

  // Inicio.
  String get newHomeForYou => _t('Para ti', 'For you');
  String get newHomeMovies => _t('Películas', 'Movies');
  String get newHomeSeries => _t('Series', 'Shows');
  String get newHomeRecommended => _t('Recomendado para ti', 'Recommended for you');
  String get newHomeSurpriseHint => _t('Elegimos algo de tu biblioteca', 'We pick something from your library');
  String get newHomeQuizHint => _t('Juega el reto de hoy', "Play today's challenge");
  String get newHomeAchievementsHint => _t('Mira lo que has conseguido', 'See what you have earned');
  String newHomeProgress(int owned, int total) => _t('$owned de $total conseguidos', '$owned of $total earned');
  String newHomeDaily(String points) => _t('Reto de hoy: $points puntos', "Today's challenge: $points points");
  String get newHomeFeatured => _t('Destacado', 'Featured');
  String newHomeLeft(String time) => _t('Quedan $time', '$time left');
  String get newHomeMovie => _t('Película', 'Movie');
  String get newHomeShow => _t('Serie', 'Show');
  String get newHomeRefresh => _t('Recargar Inicio', 'Reload Home');
  String get newHomeMenu => _t('Mi cuenta y más', 'My account and more');
  String get newHomeAvatarsHint => _t('Cambia tu avatar', 'Change your avatar');
  String get newHomeRewardsHint => _t('Títulos, medallas y más', 'Titles, medals and more');
  String get newHomeNoHub => _t('No se ha podido cargar tu Inicio.', 'Your Home could not be loaded.');

  // Ordenar Inicio.
  String signOutAsk(String name) => _t('¿Cerrar la sesión de $name en este aparato?', 'Sign $name out on this device?');
  String get editHome => _t('Editar Inicio', 'Edit Home');
  String get showSettings => _t('Mostrar ajustes', 'Show settings');
  String get arrangeHome => _t('Ordenar Inicio', 'Arrange Home');
  String get arrangeHomeHint => _t('Mueve, oculta y cambia el estilo de tus filas.', 'Move, hide and restyle your rows.');
  String get arrangeFeatured => _t('Destacados', 'Featured');
  String get arrangeHiddenRow => _t('Oculta', 'Hidden');
  String get arrangePosters => _t('Carátulas', 'Posters');
  String get arrangeImage => _t('Imagen', 'Image');
  String get arrangeBeside => _t('Vista previa al lado', 'Preview on the side');
  String get arrangeAbove => _t('Vista previa arriba', 'Preview on top');
  String get arrangeUndo => _t('Deshacer', 'Undo');
  String get arrangeRestore => _t('Restablecer', 'Reset');
  String get arrangeRestoreAsk => _t('¿Volver al orden de Fluxer? Se pierden tus cambios de Inicio.', 'Go back to the Fluxer order? Your Home changes will be lost.');
  String get arrangeDone => _t('Guardar', 'Save');
  String get arrangeCancel => _t('Cancelar', 'Cancel');
  String get arrangeLeaveAsk => _t('¿Guardar los cambios de tu Inicio?', 'Save the changes to your Home?');
  String get arrangeDiscard => _t('Descartar', 'Discard');
  String get arrangeFailed => _t('No se ha podido guardar. Prueba otra vez.', 'Could not save. Try again.');
  String get arrangeHide => _t('Ocultar', 'Hide');
  String get arrangeShow => _t('Mostrar', 'Show');
  String get arrangeStyle => _t('Estilo', 'Style');
  String get arrangeMove => _t('Mover', 'Move');
  String get arrangeFixed => _t('Esta fila está fija.', 'This row is fixed.');
  String get arrangeTv => _t(
        'OK coge la fila, arriba y abajo la mueven y OK la suelta. A la derecha: estilo y ocultar.',
        'OK picks the row up, up and down move it and OK drops it. To the right: style and hide.',
      );
  String get arrangeMouse => _t('Arrastra las filas. El ojo las oculta y las vuelve a mostrar.', 'Drag the rows. The eye hides them and brings them back.');
  String get arrangeTouch => _t('Arrastra las filas con el dedo. El ojo las oculta y las vuelve a mostrar.', 'Drag the rows with your finger. The eye hides them and brings them back.');
  String get arrangeForm => _t('Forma', 'Shape');
  String get arrangeAsUsual => _t('La normal', 'Default');
  String get arrangeCarousel => _t('Carrusel', 'Carousel');
  String get arrangeModern => _t('Moderna', 'Modern');
  String get arrangePoster => _t('Carátula', 'Poster');
  String get arrangeThumb => _t('Apaisada', 'Wide');
  String get arrangeBanner => _t('Pancarta', 'Banner');
  String get heroShowcase => _t('Escaparate', 'Showcase');
  String get setupStepHome => _t('Inicio', 'Home');
  String get setupStepMenu => _t('Menú', 'Menu');
  String get setupMenu => _t('Elige tu menú', 'Choose your menu');
  String get phoneMenu => _t('Menú en el móvil', 'Menu on your phone');
  String get phoneMenuBottom => _t('Abajo', 'Bottom');
  String get phoneMenuLeft => _t('A la izquierda', 'Left');
  String get phoneMenuBottomHint => _t('Los botones, siempre a mano en la parte de abajo.', 'The buttons, always at hand at the bottom.');
  String get phoneMenuLeftHint => _t('Se despliega desde el botón de arriba a la izquierda.', 'It opens from the button at the top left.');
  String get setupHome => _t('Así es tu Inicio', 'This is your Home');
  String get setupHomeHint => _t('Estas son las filas que vienen puestas. Puedes dejarlas así o cambiarlas a tu gusto.', 'These are the rows you start with. Keep them or change them as you like.');
  String get setupHomeYours => _t('Así queda con tus cambios.', 'This is how it looks with your changes.');
  String get setupHomeCustomize => _t('Personalizar filas de Inicio', 'Customize Home rows');
  String get setupHomeKeep => _t('Dejarlo así', 'Keep it like this');
  String get setupHomeSave => _t('Guardar y seguir', 'Save and continue');
  String get setupHomeOrder => _t('Personalizar las filas', 'Customize the rows');
  String get setupHomeReady => _t('Listo', 'Done');
  String get setupHomeUndo => _t('Quitar mis cambios', 'Undo my changes');
  String get setupOrderTv => _t(
        'OK coge la fila, arriba y abajo la mueven y OK la suelta. A la derecha: estilo, ocultar y «Listo».',
        'OK picks the row up, up and down move it and OK drops it. To the right: style, hide and "Done".',
      );
  String get setupStyleHint => _t('Muévete para ver cada estilo y elige el que quieras. Atrás vuelve a las filas.', 'Move to see each style and pick one. Back returns to the rows.');
  String setupHomeRows(int shown, int hidden) => hidden == 0
      ? _t('$shown filas', '$shown rows')
      : _t('$shown filas · $hidden ${hidden == 1 ? 'oculta' : 'ocultas'}', '$shown rows · $hidden hidden');
  String setupHomeMore(int n) => _t('y $n más', 'and $n more');
  String get setupAuto => _t('Automáticas', 'Automatic');
  String get setupManual => _t('A mano', 'Manual');
  String get setupAutoHint => _t('Se pone al día sola al abrirse.', 'It updates itself when it opens.');
  String get setupManualHint => _t('Te avisamos y tú decides cuándo. Alguna puede ser obligatoria.', 'We let you know and you decide when. Some may be required.');
  String get setupBeta => _t('Versiones beta', 'Beta versions');
  String get setupBanners => _t('Banners de Fluxer', 'Fluxer banners');
  String get demoTvHold => _t('Deja pulsado OK en una carátula', 'Hold OK on a title');
  String get demoTvMove => _t('OK coge la fila; arriba y abajo la mueven', 'OK picks the row up; up and down move it');
  String get demoTvHide => _t('A la derecha, el ojo la oculta; otra vez y vuelve', 'To the right, the eye hides it; press again to bring it back');
  String get demoMouseHold => _t('Botón derecho en el título de una fila', "Right click on a row's title");
  String get demoMouseMove => _t('Arrástrala a su sitio', 'Drag it into place');
  String get demoTouchHold => _t('Deja pulsado el título de una fila', "Hold a row's title");
  String get demoTouchMove => _t('Arrástrala con el dedo', 'Drag it with your finger');
  String get demoHide => _t('El ojo la oculta; otra vez y vuelve', 'The eye hides it; press again to bring it back');

  String get newHomeAllGenres => _t('Todos', 'All');

  // Modo Gaming: logros y avatares.
  String get menuContent => _t('Contenido', 'Content');
  String get menuGames => _t('Logros y juegos', 'Achievements & games');
  String get menuTopics => _t('Recomendaciones temáticas', 'Themed picks');
  String get myAchievements => _t('Mis logros', 'My achievements');
  String get rewardsSummary => _t('Resumen', 'Summary');
  String get rewardsMenu => _t('Recompensas', 'Rewards');
  String get rewardsAll => _t('Todo', 'All');
  String get rewardsNone => _t('Aún no has conseguido ninguna recompensa.', 'You have not earned any rewards yet.');
  String get screensavers => _t('Salvapantallas', 'Screensavers');
  String get screensaverUse => _t('Usar como salvapantallas', 'Use as screensaver');
  String get screensaverInUse => _t('Es tu salvapantallas.', 'This is your screensaver.');
  String get screensaverNotOnWeb => _t('Los salvapantallas de vídeo no están en la versión web.', 'Video screensavers are not available on the web version.');
  String get mySubscription => _t('Mi suscripción', 'My subscription');
  String get switchProfile => _t('Cambiar de perfil', 'Switch profile');
  String get wearingNow => _t('Llevas puesto', 'Wearing now');
  String get wearingNothing => _t('Nada todavía. Elige en Mis logros o en Mis avatares.', 'Nothing yet. Pick in My achievements or My avatars.');
  String get almostThere => _t('A punto de conseguir', 'Almost there');
  String get completed => _t('Completo', 'Completed');
  String get achievements => _t('Logros', 'Achievements');
  String get avatars => _t('Avatares', 'Avatars');
  String get others => _t('Otros', 'Others');
  String get wearing => _t('Puesto', 'In use');
  String get rewardNew => _t('Nuevo', 'New');
  String get myAvatars => _t('Mis avatares', 'My avatars');
  String get avatarsAll => _t('Todos', 'All');
  String get avatarsOwned => _t('Conseguidos', 'Earned');
  String get avatarsPending => _t('Pendientes', 'To earn');
  String get avatarsSecret => _t('Secretos', 'Secret');
  String get avatarsNone => _t('Aquí no hay ninguno.', 'Nothing here.');
  String avatarsMore(int n) => _t(
        n == 1 ? '1 avatar más sin conseguir' : '$n avatares más sin conseguir',
        n == 1 ? '1 more avatar to earn' : '$n more avatars to earn',
      );
  String get avatarSecret => _t('Avatar secreto', 'Secret avatar');
  String avatarPack(String name) => _t('Pack · $name', 'Pack · $name');
  String get avatarHowEarned => _t('Cómo lo conseguiste', 'How you earned it');
  String get avatarHowToEarn => _t('Cómo se consigue', 'How to earn it');
  String get avatarFromGift => _t('Te tocó en el regalo de bienvenida.', 'It came in your welcome gift.');
  String get avatarFromFluxer => _t('Te lo dio Fluxer.', 'Fluxer gave it to you.');
  String get avatarWear => _t('Usar como avatar', 'Use as avatar');
  String get avatarTakeOff => _t('Quitarme este avatar', 'Stop using this avatar');
  String get titlePick => _t('Elige tu título', 'Choose your title');
  String get titleLabel => _t('Título:', 'Title:');
  String get titleNone => _t('Sin título', 'No title');
  String get wearBadge => _t('Medalla', 'Medal');
  String get wearBadgeWhere => _t('Se ve junto a tu nombre', 'Shown next to your name');
  String wearTitle(String title) => _t('Título «$title»', 'Title "$title"');
  String get wearTitleWhere => _t('Se ve debajo de tu nombre', 'Shown below your name');
  String wearReplaces(String name) => _t('Sustituye a «$name»', 'Replaces "$name"');
  String get secretAchievement => _t('Logro secreto', 'Secret achievement');
  String get secretAchievementHint => _t('Sigue viendo y lo descubrirás.', 'Keep watching and you will find out.');
  String get rewardNotByWatching => _t('Este avatar lo da Fluxer.', 'This avatar is given by Fluxer.');
  String get rewardsFailed => _t('No se han podido cargar tus logros y avatares.', 'Your achievements and avatars could not be loaded.');
  String get rewardsSyncing => _t('Contando lo que ya has visto…', 'Counting what you have already watched…');
  String rewardsCount(int owned, int total) => _t('$owned de $total conseguidos', '$owned of $total earned');
  String get rewardsNewTitle => _t('¡Recompensas nuevas!', 'New rewards!');
  String rewardsNewText(int n) => _t(
        n == 1 ? 'Has conseguido una recompensa.' : 'Has conseguido $n recompensas.',
        n == 1 ? 'You have earned a reward.' : 'You have earned $n rewards.',
      );

  String get medalWon => _t('¡Logro conseguido!', 'Achievement earned!');
  String medalMore(int n) => _t(n == 1 ? 'y otra recompensa más' : 'y otras $n recompensas más', n == 1 ? 'and one more reward' : 'and $n more rewards');

  String get motion => _t('Animaciones y efectos', 'Animations and effects');
  String get motionHint => _t(
        'Apágalas si la app va a tirones en este aparato. También se quitan la nieve y los demás efectos de temporada, y las luces y adornos se quedan quietos.',
        'Turn them off if the app stutters on this device. Snow and the other seasonal effects go too, and lights and decorations stay still.',
      );

  String get sounds => _t('Sonidos', 'Sounds');
  String get soundsHint => _t('Al cambiar de elemento con el mando o el teclado, los avisos y el Quiz. Con un vídeo nunca suenan.', 'Moving between items with the remote or keyboard, notices and the Quiz. Never during a video.');
  String get soundsAll => _t('Todos', 'All');
  String get soundsQuiz => _t('Solo en el Quiz', 'Quiz only');
  String get soundsNone => _t('Ninguno', 'None');

  String get intro => _t('Animación de FluxerPlayer al empezar', 'FluxerPlayer animation at the start');
  String get introHint => _t('Antes de una película o un episodio, solo si empieza desde el principio. No sale cuando el siguiente episodio salta solo. Se salta con OK o tocando la pantalla.', 'Before a movie or an episode, only when it starts from the beginning. Not when the next episode plays on its own. Skip it with OK or by tapping the screen.');

  String get loadingVideo => _t('Cargando vídeo…', 'Loading Stream...');

  String get nowWatching => _t('Estás viendo', 'You\'re watching');
  String nowWatchingSeason(int n) => _t('T$n', 'S$n');

  String get rewardsQuiet => _t('Ocultar avisos de logros durante un vídeo', 'Hide achievement pop-ups during a video');
  String get rewardsQuietHint => _t('Salen al cerrar el vídeo.', 'They show once you close the video.');

  // Fluxer Quiz.
  String get quiz => 'Fluxer Quiz';
  String get quizFailed => _t('Algo ha fallado. Prueba otra vez en un momento.', 'Something went wrong. Please try again in a moment.');
  String get quizDaily => _t('Reto de hoy', "Today's challenge");
  String quizDailyHint(int n) => _t(
        '$n preguntas, las mismas para todos. Solo tienes un intento.',
        '$n questions, the same for everyone. You only get one try.',
      );
  String get quizDailyPlaying => _t('Lo dejaste a medias. La pregunta que tenías delante sigue corriendo.', 'You left it halfway. The question you were on is still running.');
  String get quizDailyDone => _t('Hecho. Mañana hay otro.', 'Done. There is a new one tomorrow.');
  String get quizNoDaily => _t('Hoy no hay reto.', 'There is no challenge today.');
  String get quizDailyUpdate => _t('Para jugar el reto de hoy, actualiza FluxerPlayer.', "Update FluxerPlayer to play today's challenge.");
  String get quizPlay => _t('Jugar', 'Play');
  String get quizResume => _t('Seguir', 'Resume');
  String get quizFree => _t('Partida libre', 'Free play');
  /// [mixed]: con las que hace la app con las fichas del servidor.
  String quizFreeHint(int n, {required bool mixed}) => mixed
      ? _t('$n preguntas, también con carteles, sintonías y escenas. No cuenta para la clasificación.', '$n questions, also with posters, themes and scenes. It does not count for the ranking.')
      : _t('$n preguntas. No cuenta para la clasificación.', '$n questions. It does not count for the ranking.');
  String get quizAskTheme => _t('¿De qué serie es esta sintonía?', 'Which show is this theme from?');
  String get quizAskImage => _t('¿De qué película es esta imagen?', 'Which movie is this image from?');
  String get quizAskCover => _t('¿Qué película es?', 'Which movie is this?');
  String get quizAskEpisode => _t('¿De qué serie es esta imagen?', 'Which show is this image from?');
  String get quizAskSynopsis => _t('¿De qué película es esta sinopsis?', 'Which movie is this synopsis from?');
  String quizAskAbsent(String title) => _t('¿Quién NO aparece en «$title»?', 'Who is NOT in "$title"?');
  String get quizAskYear => _t('¿En qué año se estrenó esta película?', 'What year was this movie released?');
  String get quizAskStarted => _t('¿En qué año comenzó esta serie?', 'What year did this show start?');
  String get quizAskDirector => _t('¿Quién dirige esta película?', 'Who directed this movie?');
  String get quizAskCast => _t('¿Quién actúa en esta película?', 'Who acts in this movie?');
  String get quizHalfPoints => _t('· Mitad de puntos', '· Half points');
  String get quizAskFirst => _t('¿Cuál se estrenó antes?', 'Which one was released first?');
  String get quizAskCommon => _t('¿En qué película salen estos dos actores?', 'Which movie are these two actors in?');
  String quizBothIn(String a, String b, String title) => _t('$a y $b, en $title.', '$a and $b, in $title.');
  String quizAskCharacter(String title) => _t('En la película «$title», ¿cómo se llama el personaje que interpreta este actor?', 'In the movie "$title", what is the name of the character this actor plays?');
  String quizPlays(String actor, String role, String title) => _t('$actor es $role en $title.', '$actor is $role in $title.');
  String get quizYes => _t('Sí', 'Yes');
  String get quizNo => _t('No', 'No');
  String quizFactDirected(String who, String title) => _t('¿$who dirigió «$title»?', 'Did $who direct "$title"?');
  String quizFactAppears(String who, String title) => _t('¿$who aparece en «$title»?', 'Is $who in "$title"?');
  String quizNotIn(String who) => _t('$who no sale', '$who is not in it');
  String quizFactPlays(String who, String role, String title) => _t('En «$title», ¿el personaje de $who se llama $role?', 'In "$title", is $who\'s character called $role?');
  String quizFactLasts(String title, int minutes) => switch (minutes) {
        90 => _t('¿«$title» dura más de una hora y media?', 'Is "$title" longer than an hour and a half?'),
        150 => _t('¿«$title» dura más de dos horas y media?', 'Is "$title" longer than two and a half hours?'),
        _ => _t('¿«$title» dura más de ${minutes ~/ 60} horas?', 'Is "$title" longer than ${minutes ~/ 60} hours?'),
      };
  String quizLasts(int minutes) => '${minutes ~/ 60} h ${minutes % 60} min';
  String quizFactLonger(String a, String b) => _t('¿«$a» dura más que «$b»?', 'Is "$a" longer than "$b"?');
  String quizFactBefore(String title, int year) => _t('¿«$title» se estrenó antes del año $year?', 'Was "$title" released before $year?');
  String quizFactStarted(String title, int year) => _t('¿La serie «$title» empezó antes del año $year?', 'Did the show "$title" start before $year?');
  String get quizAskMine => _t('¿Qué serie has visto más horas?', 'Which show have you watched the most?');
  String quizMineHours(String name, int hours) => _t('Llevas unas $hours horas de $name.', 'You have watched about $hours hours of $name.');
  String quizDirectedBy(String name) => _t('Dirección: $name', 'Directed by $name');
  String get quizNotEnough => _t('Todavía no hay bastantes preguntas así.', 'There are not enough questions like that yet.');
  String get quizCategory => _t('Categoría', 'Category');
  String get quizLevel => _t('Dificultad', 'Difficulty');
  String get quizAllCategories => _t('Todo', 'Everything');
  String get quizAnyDifficulty => _t('Cualquiera', 'Any');
  String quizDifficulty(int d) => switch (d) { 1 => _t('Fácil', 'Easy'), 2 => _t('Normal', 'Normal'), _ => _t('Difícil', 'Hard') };
  String get quizRanking => _t('Clasificación', 'Ranking');
  String get quizStats => _t('Mis estadísticas', 'My stats');
  String get quizReleasePicks => _t('Elegir al soltar la cruceta', 'Pick when releasing the arrow');
  String quizQuestion(int n, int total) => _t('Pregunta $n de $total', 'Question $n of $total');
  String quizPoints(int n) => _t(n == 1 ? '1 punto' : '$n puntos', n == 1 ? '1 point' : '$n points');
  String quizStreak(int n) => _t('Racha de $n', 'Streak of $n');
  String get quizKeysHint => _t('Pulsa una *dirección* y confirma con OK', 'Press a *direction* and confirm with OK');
  String get quizKeysReleaseHint => _t('Mantén pulsada una *dirección* y suéltala para responder', 'Hold a *direction* and release it to answer');
  String quizSeconds(int n) => _t(n == 1 ? 'segundo' : 'segundos', n == 1 ? 'second' : 'seconds');
  String get quizRight => _t('¡Correcto!', 'Correct!');
  String get quizWrong => _t('Incorrecto', 'Wrong');
  String get quizTimeUp => _t('Se acabó el tiempo', "Time's up");
  String get quizHubLost => _t('Sin conexión: esta no cuenta, sigues con las de tu biblioteca', "No connection: this one doesn't count, you go on with your library's");
  String get quizNext => _t('Siguiente', 'Next');
  String get quizSeeResult => _t('Ver resultado', 'See result');
  String get quizLeaveTitle => _t('¿Salir de la partida?', 'Leave the game?');
  String quizLeaveDaily({required bool running}) => [
        if (running) _t('El tiempo de esta pregunta sigue corriendo.', 'The clock for this question keeps running.'),
        _t('Puedes seguir el reto hasta medianoche.', 'You can resume the challenge until midnight.'),
      ].join(' ');
  String get quizLeaveFree => _t('Esta partida se pierde.', 'This game will be lost.');
  String get quizLeave => _t('Salir', 'Leave');
  String get quizKeepPlaying => _t('Seguir jugando', 'Keep playing');
  String get quizResult => _t('Resultado', 'Result');
  String quizHits(int n, int total) => _t('$n de $total aciertos', '$n of $total correct');
  String get quizPerfectGame => _t('¡Partida perfecta!', 'Perfect game!');
  String get quizSource => _t(
        'Preguntas adaptadas de Open Trivia Database (opentdb.com), con licencia CC BY-SA 4.0.',
        'Questions adapted from Open Trivia Database (opentdb.com), licensed under CC BY-SA 4.0.',
      );
  String get quizBestStreak => _t('Mejor racha', 'Best streak');
  String get quizWon => _t('Has conseguido', 'You have earned');
  String get quizAgain => _t('Otra partida', 'Play again');
  String get quizBack => _t('Volver', 'Back');
  String get quizWeek => _t('Semana', 'Week');
  String get quizPodiumTitle => _t('Los mejores de la semana', 'Top of the week');
  String get quizMonth => _t('Mes', 'Month');
  String get quizAllTime => _t('Siempre', 'All time');
  String get quizNoRanking => _t('Todavía no hay nadie.', 'Nobody here yet.');
  String get quizNotListed => _t('No sales aquí: elige tu nombre para aparecer.', 'You are not listed: choose a name to appear.');
  String get quizName => _t('Nombre en la clasificación', 'Name in the ranking');
  String get quizNameHint => _t(
        'Este nombre lo verán los demás usuarios en la clasificación. Puedes no salir y jugar igual.',
        'Other users will see this name in the ranking. You can play without appearing.',
      );
  String get quizNameChange => _t('Cambiar nombre', 'Change name');
  String get quizNameSave => _t('Salir con este nombre', 'Appear with this name');
  String get quizNameHide => _t('No salir', 'Do not appear');
  String get quizNameNone => _t('Sin nombre público en la clasificación. Pulsa para ponerlo', 'No public name in the ranking. Press to set one');
  String quizNameShort(String name) => _t('Nombre público: $name', 'Public name: $name');
  String get quizNameNoneShort => _t('Sin nombre público', 'No public name');
  String quizNameIs(String name) => _t('Nombre público en la clasificación: $name. Pulsa para cambiarlo', 'Public name in the ranking: $name. Press to change it');
  String quizRecent(int days) => _t('Reto diario · Últimos $days días', 'Daily challenge · Last $days days');
  String get quizToday => _t('Hoy', 'Today');
  String get quizNotPlayed => _t('sin jugar', 'not played');
  String quizDay(DateTime d) =>
      '${d.day} ${_t('ene feb mar abr may jun jul ago sep oct nov dic', 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec').split(' ')[d.month - 1]}';
  String get quizGames => _t('Partidas', 'Games');
  String get quizDailies => _t('Retos diarios', 'Daily challenges');
  String get quizPerfect => _t('Sin fallos', 'Perfect');
  String get quizBestScore => _t('Mejor puntuación', 'Best score');
  String get quizCorrect => _t('Aciertos', 'Correct answers');
  String get quizAverage => _t('Media al acertar', 'Average when correct');

  // Asistente del principio y Ajustes → FluxerPlayer.
  String get fluxerPlayerSettingsSubtitle => _t('Ordenar Inicio, banners y asistente inicial', 'Arrange Home, banners and setup assistant');
  String get setupTitle => _t('Pon FluxerPlayer a tu gusto', 'Make FluxerPlayer yours');
  String get setupSubtitle => _t(
        'Puedes cambiar tus preferencias en cualquier momento desde Ajustes.',
        'You can change your preferences at any time in Settings.',
      );
  String get setupKeepDefaults => _t('Dejarlo por defecto', 'Use the defaults');
  String get setupKeepMine => _t('Dejarlo como lo tengo', 'Keep it as I have it');
  String get setupCustomize => _t('Personalizar', 'Customize');
  String get setupFinish => _t('Terminar', 'Finish');
  String get continueLabel => _t('Continuar', 'Continue');
  String setupStepOf(int step, int total) => _t('Paso $step de $total', 'Step $step of $total');
  String get setupUpdates => _t('Actualizaciones y avisos', 'Updates and notices');
  String get setupAgain => _t('Repetir el asistente inicial', 'Run the setup assistant again');
  String get setupAgainSubtitle => _t('Tema, Inicio y actualizaciones', 'Theme, Home and updates');
  String get banners => _t('Mostrar banners de Fluxer', 'Show Fluxer banners');
  String get bannersHint => _t(
        'Avisos, novedades y promociones debajo de los destacados en Inicio.',
        'Notices, news and offers below the highlights on Home.',
      );
  String get setupStepTheme => _t('Tema', 'Theme');
  String get setupStepUpdates => _t('Actualizaciones', 'Updates');
  String get setupLater => _t('Puedes cambiarlo más tarde en Ajustes.', 'You can change it later in Settings.');

  String screensaverName(String id) => switch (id) {
        'moonfin' => 'Moonfin',
        'digital_clock' => _t('Reloj digital', 'Digital clock'),
        'hoguera' => _t('Hoguera', 'Campfire'),
        'gargantua' => 'Gargantua',
        'lineas' => _t('Líneas Windows', 'Windows lines'),
        'natura' => 'Natura',
        'carta' => _t('Carta de ajuste', 'Test card'),
        'garden' => 'Garden',
        _ => id,
      };

  String get platforms => _t('Plataformas', 'Platforms');

  /// Las filas de favoritos del inicio, mientras Moonfin no las traduzca.
  String favoritesRow(String text) => !_es
      ? text
      : switch (text) {
          'Favorite Movies' => 'Películas favoritas',
          'Favorite Series' => 'Series favoritas',
          'Favorite Episodes' => 'Episodios favoritos',
          'Favorite People' => 'Personas favoritas',
          'Favorite Artists' => 'Artistas favoritos',
          'Favorite Music Videos' => 'Vídeos musicales favoritos',
          'Favorite Albums' => 'Álbumes favoritos',
          'Favorite Songs' => 'Canciones favoritas',
          _ => text,
        };
  // «Universos»: todo lo de Harry Potter, de Star Wars…
  String get universes => _t('Universos', 'Universes');
  String get universeMusic => _t('Música en universos y sagas', 'Music in universes and sagas');
  String get universeMusicHint => _t('Suena al entrar en uno.', 'Plays when you open one.');
  String get universeMusicVolume => _t('Volumen de la música en universos y sagas', 'Volume of the music in universes and sagas');
  String get universesHint => _t('Todo lo de tus historias favoritas, junto: películas, series y más', 'Everything from your favourite stories in one place: movies, series and more');
  String get noUniverses => _t('No hay universos ahora mismo.', 'No universes right now.');
  String get universesLoadFailed => _t('No se han podido cargar los universos.', 'The universes could not be loaded.');
  String get universeLoadFailed => _t('No se ha podido abrir el universo.', 'Could not open the universe.');
  String universeKind(FluxerUniverseKind? kind) => switch (kind) {
        null => _t('Todo', 'All'),
        FluxerUniverseKind.movies => _t('Películas', 'Movies'),
        FluxerUniverseKind.series => _t('Series', 'Series'),
        FluxerUniverseKind.animation => _t('Animación', 'Animation'),
        FluxerUniverseKind.extras => _t('Documentales y programas', 'Documentaries and shows'),
      };
  String universeStatus(FluxerUniverseStatus status) => switch (status) {
        FluxerUniverseStatus.all => _t('Vistas y sin ver', 'Watched and unwatched'),
        FluxerUniverseStatus.unwatched => _t('Sin ver', 'Unwatched'),
        FluxerUniverseStatus.started => _t('A medias', 'In progress'),
        FluxerUniverseStatus.watched => _t('Vistas', 'Watched'),
      };
  String universeSort(FluxerUniverseSort sort) => switch (sort) {
        FluxerUniverseSort.release => _t('Por orden de estreno', 'Release order'),
        FluxerUniverseSort.newest => _t('Lo más nuevo primero', 'Newest first'),
        FluxerUniverseSort.name => _t('Nombre', 'Name'),
        FluxerUniverseSort.rating => _t('Valoración', 'Rating'),
      };
  String universeCounts(int movies, int series) => [
        if (movies > 0) sagaMovies(movies),
        if (series > 0) _t(series == 1 ? '1 serie' : '$series series', '$series series'),
      ].join(' · ');
  String get universe => _t('Universo', 'Universe');
  String get universeAll => _t('Ver todo', 'See all');
  String get universeOthers => _t('Otros', 'Others');
  String get universeSagaMissing => _t('Aún no la tenemos', 'Not available yet');
  String get universeSearchHere => _t('Buscar en este universo', 'Search this universe');
  String get universesSearch => _t('Buscar universos', 'Search universes');
  String get universesNoMatch => _t('No hay ninguno con esa búsqueda o ese filtro.', 'None match that search or filter.');
  String universesFilter(FluxerUniversesFilter filter) => switch (filter) {
        FluxerUniversesFilter.all => _t('Todos', 'All'),
        FluxerUniversesFilter.started => _t('Empezados', 'Started'),
        FluxerUniversesFilter.fresh => _t('Sin empezar', 'Not started'),
        FluxerUniversesFilter.series => _t('Con series', 'With series'),
      };
  String universesSort(FluxerUniversesSort sort) => switch (sort) {
        FluxerUniversesSort.featured => _t('Destacados', 'Featured'),
        FluxerUniversesSort.name => _t('Nombre', 'Name'),
        FluxerUniversesSort.biggest => _t('Con más títulos', 'Most titles'),
      };
  String get universeCopyMark => _t('Ver la parodia', 'Watch the knock-off');
  String get universeOriginalMark => _t('Ver la real', 'Watch the real one');
  String universeLatest(int year) => _t('Las de $year', 'From $year');
  String get universeAlone => _t('Estas no copian a nadie', 'These copy no one');
  String get universeSidesHint => _t(
        'A la izquierda, la película de verdad. A la derecha, su copia. La etiqueta dice cuántos días antes o después salió.',
        'On the left, the real film. On the right, its knock-off. The badge says how many days before or after it came out.',
      );
  String universeCopiesWatched(int watched, int total) => _t('Has visto $watched de $total parodias', '$watched of $total knock-offs watched');
  String universeDays(int days) => _t(
        days == 0 ? 'mismo\ndía' : '${days.abs() == 1 ? 'día' : 'días'}\n${days < 0 ? 'antes' : 'después'}',
        days == 0 ? 'same\nday' : '${days.abs() == 1 ? 'day' : 'days'}\n${days < 0 ? 'before' : 'after'}',
      );
  String universeRating(String rating) => _t('Nota $rating', 'Rated $rating');
  String get universeSeen => _t('Vista', 'Watched');
  String universeWatched(int watched, int total) => _t('Has visto $watched de $total', '$watched of $total watched');
  String get topics => _t('Temáticas', 'Themes');
  String get noTopics => _t('No hay temáticas ahora mismo.', 'No themes right now.');
  String get topicsLoadFailed => _t('No se han podido cargar las temáticas.', 'The themes could not be loaded.');
  String get topicTitlesFailed => _t('No se han podido cargar los títulos.', 'The titles could not be loaded.');
  String get noTopicTitles => _t('No hay títulos ahora mismo.', 'No titles right now.');
  String platformTab(FluxerPlatformTab tab) => switch (tab) {
        FluxerPlatformTab.all => _t('Todo', 'All'),
        FluxerPlatformTab.movies => _t('Películas', 'Movies'),
        FluxerPlatformTab.series => _t('Series', 'Series'),
        FluxerPlatformTab.documentaries => _t('Documentales', 'Documentaries'),
      };
  String get sort => _t('Ordenar', 'Sort');
  String platformSort(FluxerPlatformSort sort) => switch (sort) {
        FluxerPlatformSort.added => _t('Añadidos recientemente', 'Recently added'),
        FluxerPlatformSort.name => _t('Nombre', 'Name'),
        FluxerPlatformSort.year => _t('Año', 'Year'),
        FluxerPlatformSort.rating => _t('Valoración', 'Rating'),
      };
  String topRatedIn(String platform) => _t('Mejor valorados en $platform', 'Top rated on $platform');
  String get recentlyAdded => _t('Añadidos recientemente', 'Recently added');
  String get allTitles => _t('Todos los títulos', 'All titles');
  String searchIn(String platform) => _t('Buscar en $platform', 'Search $platform');
  String get nothingWithFilters => _t('No hay nada con esos filtros.', 'Nothing matches those filters.');
  String get noPlatforms => _t('No hay plataformas ahora mismo.', 'No platforms right now.');
  String titlesCount(int n) => _t(n == 1 ? '1 título' : '$n títulos', n == 1 ? '1 title' : '$n titles');
  String get signInWithFluxer => _t('Entrar con Fluxer', 'Sign in with Fluxer');
  String get signInWithFluxerSubtitle => _t(
        'Con tu cuenta de Fluxer: un código o la web, sin contraseñas',
        'With your Fluxer account: a code or the web, no passwords',
      );
  String get continueWithFluxer => _t('Continuar con Fluxer', 'Continue with Fluxer');
  String continueWithFluxerSubtitle(String server) =>
      _t('$server · con tu cuenta de Fluxer', '$server · with your Fluxer account');
  String get addOtherServer => _t('Añadir otro servidor', 'Add another server');
  String get orWithPassword => _t('o con contraseña', 'or with a password');
  String get stepOpen => _t('En tu móvil u ordenador, entra en', 'On your phone or computer, go to');
  String get stepCode => _t('Escribe este código', 'Enter this code');
  String get stepAccept => _t(
        'Elige tu cuenta y pulsa «Dar acceso a la app»',
        'Choose your account and tap “Give the app access”',
      );
  String get orScan => _t('O escanea con el móvil', 'Or scan with your phone');
  String get openFluxerAccount =>
      _t('Entrar con mi cuenta de Fluxer', 'Sign in with my Fluxer account');
  String get waiting => _t('Esperando a que lo aceptes…', 'Waiting for you to accept…');
  String get gettingCode => _t('Pidiendo un código…', 'Getting a code…');
  String get connecting => _t('Conectando con tu servidor…', 'Connecting to your server…');
  String get newCode => _t('Pedir otro código', 'Get a new code');
  String get back => _t('Volver', 'Back');
  String get hubUnreachable => _t(
        'No se ha podido conectar con Fluxer. Puede que estemos actualizando el servicio: vuelve a intentarlo en un minuto.',
        'Could not connect to Fluxer. We may be updating the service: please try again in a minute.',
      );
  String get stillTrying =>
      _t('Sin conexión con Fluxer, reintentando…', 'No connection to Fluxer, retrying…');
  String get later => _t('Más tarde', 'Later');
  String get renew => _t('Renovar', 'Renew');
  String get planTitle => _t('Tu plan de Fluxer', 'Your Fluxer plan');
  String planNotActive(String label) => _t(
        'Tu plan está «$label». Renuévalo para seguir viendo Fluxer.',
        'Your plan is “$label”. Renew it to keep watching Fluxer.',
      );
  String planEndsSoon(DateTime endsAt, int days) {
    final date = '${endsAt.day.toString().padLeft(2, '0')}/${endsAt.month.toString().padLeft(2, '0')}';
    if (days <= 1) {
      return _t('Tu plan caduca hoy o mañana ($date). Renuévalo para no quedarte sin Fluxer.',
          'Your plan ends today or tomorrow ($date). Renew it to keep watching.');
    }
    return _t('Tu plan caduca en $days días ($date). Renuévalo para no quedarte sin Fluxer.',
        'Your plan ends in $days days ($date). Renew it to keep watching.');
  }

  // Sagas de películas.
  String get saga => _t('Saga', 'Saga');

  // Efecto «Sakura».
  String get sakuraSize => _t('Tamaño de los pétalos', 'Petal size');
  String get sakuraSmall => _t('Pequeño', 'Small');
  String get sakuraNormal => _t('Normal', 'Normal');
  String get sakuraLarge => _t('Grande', 'Large');
  String get sakuraSuper => _t('Súper grande', 'Extra large');
  String get sakuraUltra => _t('Ultra grande', 'Ultra large');
  String get sakuraGiant => _t('Gigante', 'Giant');

  // Barra de inicio de estilo Fluxer.
  String get featured => _t('Destacados', 'Featured');
  String get watchNow => _t('Ver ahora', 'Watch now');
  String get moreInfo => _t('Más info', 'More info');
  String get mediaBarSlider => 'Kayrousel';
  String get mediaBarSliderHint => _t('Exclusivo de FluxerPlayer. Imagen con botones y los destacados debajo, sin llenar la pantalla', 'Only on FluxerPlayer. Artwork with buttons and the featured titles below, without filling the screen');
  String get mediaBarFluxer => _t('Cartelera', 'Billboard');
  String get mediaBarMoonfin => _t('Portada', 'Cover');
  String get onlyFluxerPlayer => _t('Exclusivo de FluxerPlayer', 'Only on FluxerPlayer');
  String get themeStoreFluxer => _t('Exclusivos de Fluxer', 'Fluxer exclusives');
  String get themeStoreMore => _t('Más temas', 'More themes');
  String get mediaBarFluxerHint => _t('Exclusivo de FluxerPlayer. Fondo grande y una franja con los pósteres', 'Only on FluxerPlayer. Large backdrop and a strip of posters');
  // El nombre de la saga es el de Wikidata, tal cual («trilogía de Iron Man»).
  String sagaLine(String name, int position, int total) =>
      _t('$name · $position de $total', '$name · $position of $total');
  String sagaTitle(String name) => name;
  String sagasOf(String title) => _t('Sagas de $title', '$title sagas');
  String get sagaNotAvailable => _t('No disponible', 'Not available');
  String get sagaNotYet => _t('No la tenemos todavía', "We don't have it yet");
  String sagaComingSoon(int? year) =>
      year == null ? _t('Próximamente', 'Coming soon') : _t('Próximamente ($year)', 'Coming soon ($year)');
  String get sagaRequested => _t('Pedida', 'Requested');
  String get sagaAlreadyRequested =>
      _t('Ya la has pedido. Te avisaremos cuando llegue.', "You've already requested it. We'll let you know when it arrives.");
  String sagaInPackage(String name) => _t('Incluida en el paquete $name', 'Included in the $name pack');
  String sagaInPackageLong(String name) => _t(
        'La tenemos en el paquete extra $name. Puedes activarlo desde Mi cuenta en la web de Fluxer.',
        'We have it in the $name extra pack. You can turn it on from My account on the Fluxer website.',
      );
  String get sagaHidden => _t('No está disponible en tu cuenta.', "It isn't available on your account.");
  String get sagaRequest => _t('Pedir película', 'Request movie');
  String get sagaRequestSeries => _t('Pedir serie', 'Request series');
  String get sagaEpisodes => _t('Ver episodios', 'See episodes');
  String sagaSeasons(int n) => _t(n == 1 ? '1 temporada' : '$n temporadas', n == 1 ? '1 season' : '$n seasons');
  String sagaTitlesCount(int available, int total) => _t('$available de $total títulos', '$available of $total titles');
  String get sagaRequestSent =>
      _t('Pedida. Te avisaremos cuando llegue.', "Requested. We'll let you know when it arrives.");
  String sagaRequestsLeft(int n) => _t(
        n == 1 ? 'Te queda 1 petición hoy.' : 'Te quedan $n peticiones hoy.',
        n == 1 ? '1 request left today.' : '$n requests left today.',
      );
  String get sagaNoRequestsLeft =>
      _t('Ya has hecho las peticiones de hoy. Mañana podrás pedir más.', "You've used today's requests. You can ask for more tomorrow.");
  String get sagaRequestFailed => _t('No se ha podido pedir. Inténtalo de nuevo.', 'Could not request it. Please try again.');
  String get sagasRow => _t('Sagas', 'Sagas');
  String get sagaStyle => _t('Estilo de las sagas', 'Saga style');
  String get sagaStyleHint => _t('Cómo se abre una saga', 'How a saga opens');
  String get sagaStyleDetail => _t('Como las demás fichas', 'Like other detail pages');
  String get sagaLoadFailed => _t('No se ha podido abrir la saga.', 'Could not open the saga.');
  String sagaMovies(int n) => _t(n == 1 ? '1 película' : '$n películas', n == 1 ? '1 movie' : '$n movies');
  String get sagaOpen => _t('Abrir', 'Open');
  String get sagaMarkWatched => _t('Marcar como vistas', 'Mark as watched');
  String get sagaMarkYes => _t('Sí, marcar como vistas', 'Yes, mark as watched');
  String sagaMarkQuestion(int movies, int series) => _t(
        '¿Seguro que has visto ${switch ((movies, series)) {
          (1, 0) => 'esta película',
          (0, 1) => 'esta serie',
          (_, 0) => 'todas estas películas',
          (0, _) => 'todas estas series',
          _ => 'todas estas películas y series',
        }}?',
        'Have you really watched all of these?',
      );
  String get sagaMarkEpisodes => _t('De las series se marcan todos los episodios.', 'Every episode of the series will be marked.');
  String get sagaAllWatched => _t('Ya lo tienes todo visto.', 'You have already watched everything.');
  String sagaMarking(int done, int total) => _t('Marcando $done de $total', 'Marking $done of $total');
  String sagaMarked(int n) => _t(n == 1 ? 'Marcada como vista.' : '$n marcadas como vistas.', '$n marked as watched.');
  String sagaMarkFailed(int n) => _t(
        n == 1 ? 'Esta no se ha podido marcar. ¿Lo intentamos otra vez?' : 'Estas $n no se han podido marcar. ¿Lo intentamos otra vez?',
        '$n could not be marked. Try again?',
      );
  String sagaWatched(int n) => _t(n == 1 ? '1 vista' : '$n vistas', '$n watched');
  String get sagaPlay => _t('Reproducir', 'Play');
  String get sagaResume => _t('Continuar', 'Resume');
  String get sagaMoreInfo => _t('Más información', 'More info');
  String get noSagas => _t('No hay sagas ahora mismo.', 'No sagas right now.');
  String get allGenresButton => _t('Mostrar todos los géneros', 'Show all genres');
  String get allSagasButton => _t('Ver todas las sagas', 'See all sagas');
  String get allUniversesButton => _t('Ver todos los universos', 'See all universes');
  String get allLibrariesButton => _t('Ver todas las bibliotecas', 'See all libraries');
  String get allPlatformsButton => _t('Ver todas las plataformas', 'See all platforms');
  String get menuLoading => _t('Cargando…', 'Loading…');
  String get noGenres => _t('No hay géneros.', 'No genres.');
  String get menuListFailed => _t('No se ha podido cargar.', 'Could not load.');
  String sagaMoviesCount(int available, int total) =>
      _t('$available de $total películas', '$available of $total movies');

  // Banda al pie del póster.
  String get posterMovie => _t('Película', 'Movie');
  String get posterSeries => _t('Serie', 'Series');
  String get posterEpisode => _t('Episodio', 'Episode');
  String get posterSaga => _t('Saga', 'Saga');
  String get posterTv => _t('Programa TV', 'TV show');
  String get fluxerTrendingSource => _t('Tendencias de Fluxer', 'Fluxer trending');
  String get themeFluxerSubtitle => _t('Los colores de Fluxer y su disposición en cada aparato', 'Fluxer colors and layout on every device');
  String get skip => _t('Omitir', 'Skip');
  String get setupPickTv => _t('Muévete para verlo y pulsa OK para elegir', 'Move to preview it and press OK to choose');
  String get setupPickMouse => _t('Pasa el ratón para verlo y haz clic para elegir', 'Hover to preview it and click to choose');
  String get skipKeepDefault => _t('Saltar y dejarlo por defecto', 'Skip and keep the default');
  String useOption(String name) => _t('Usar «$name»', 'Use "$name"');
  String get pickThemeTitle => _t('Elige tu tema', 'Choose your theme');
  String get fluxerThemes => _t('Temas Fluxer', 'Fluxer themes');
  String? themeDescription(String id) => switch (id) {
        'moonfin' => _t('Fondo gris muy oscuro, con botones y detalles en azul.', 'Very dark gray, with blue buttons and details.'),
        'neon_pulse' => _t(
            'Fondo violeta oscuro, botones fucsia y detalles en turquesa. El marco luminoso destaca la selección.',
            'Dark violet, fuchsia buttons and turquoise details. A glowing frame marks the selection.',
          ),
        'glass' => _t('Paneles translúcidos como el cristal, con un marco blanco en la selección.', 'See-through panels like glass, with a white frame on the selection.'),
        '8bit_hero' => _t('Letra de píxeles y colores de videojuego clásico.', 'Pixel lettering and classic video game colors.'),
        'fluxer' => _t('Los colores de Fluxer: azul noche con botones violeta.', "Fluxer's colors: midnight blue with violet buttons."),
        _ => null,
      };
  String get basicFluxerTheme => _t('Fluxer básico', 'Fluxer basic');
  String get dynamicTheme => _t('Dinámico', 'Dynamic');
  String dynamicThemeHint(String? today) => today == null
      ? _t('Cambia solo según la época del año.', 'Changes by itself with the time of year.')
      : _t(
              'Cada día pone el tema que toca: Navidad en sus fechas, otros en las suyas y el normal el resto del año. Hoy: $today.',
              'Puts on the right theme each day: Christmas on its dates, others on theirs and the usual one the rest of the year. Today: $today.',
            );
  String get themeCustomize => _t('Personalizar', 'Customize');
  String get themeTitle => _t('Tema', 'Theme');
  String get themeSubtitle => _t('Tu tema, sus colores, efectos y adornos', 'Your theme, its colors, effects and ornaments');
  String get yourTheme => _t('Tu tema', 'Your theme');
  String get themeCustomizeHint => _t('Colores, efecto, salvapantallas, adornos y sonido', 'Colors, effect, screensaver, ornaments and sound');
  String get themeMore => _t('Más opciones', 'More options');
  String get themeMoreHint => _t('Todos los colores, la forma, cada adorno y la carga', 'All colors, shape, each ornament and loading');
  String get themeMoreColors => _t('Más combinaciones de colores', 'More color schemes');
  String get themePreviewHint => _t('Muévete por las opciones para ver cómo queda.', 'Move through the options to see how it looks.');
  String get themeChanged => _t('Cambiado por ti', 'Changed by you');
  String get themeAsComes => _t('Como viene en el tema', 'As the theme brings it');
  String get themeReset => _t('Restablecer el tema', 'Reset the theme');
  String get themeResetAsk => _t('¿Restablecer el tema?', 'Reset the theme?');
  String get themeResetHint => _t('Quita lo que has cambiado en este tema. Lo bloqueado se queda.', 'Removes your changes to this theme. Anything locked stays.');
  String get themeLocked => _t('Lo bloqueado', 'Locked');
  String get themeNoneLocked => _t('Lo que quieres que no cambie nunca con el tema', 'What you never want the theme to change');
  String get screensaverWhen => _t('Cuándo sale el salvapantallas', 'When the screensaver shows');
  String get screensaverWhenHint => _t('Tiempo de espera, brillo y probarlo', 'Waiting time, brightness and trying it');
  String get themeNoLocks => _t(
        'No tienes nada bloqueado. En Personalizar, el candado de cada opción la deja fija aunque cambie el tema.',
        'Nothing is locked. In Customize, the padlock next to each option keeps it even when the theme changes.',
      );
  String get themeLocksHint => _t('No cambia aunque cambie el tema. Elige una para quitarle el bloqueo.', 'Stays even when the theme changes. Pick one to unlock it.');
  String themeLockTitle(String option) => _t('Bloquear «$option»', 'Lock "$option"');
  String themeLockText(String value) => _t('Se queda en «$value» aunque cambie el tema.', 'Stays on "$value" even when the theme changes.');
  String get themeLockWhen => _t('¿Cuándo?', 'When?');
  String get themeLockPlace => _t('¿Dónde?', 'Where?');
  String themeLockOnly(String theme) => _t('Solo en $theme', 'Only in $theme');
  String get themeLockAll => _t('En todos los temas', 'In all themes');
  String get themeLockEverywhere => _t('En todos mis aparatos', 'On all my devices');
  String get themeLockHere => _t('Solo en este aparato', 'Only on this device');
  String themeLockWarning(String value, String theme) =>
      _t('«$value» es de $theme. Si lo bloqueas en todos los temas, saldrá todo el año.', '"$value" belongs to $theme. Locked in all themes, it will show all year.');
  String get themeLockDo => _t('Bloquear', 'Lock');
  String get themeUnlock => _t('Quitar el bloqueo', 'Unlock');
  String get themeUnlockNo => _t('Dejarlo así', 'Leave it');
  String themeUnlockText(String value, String where) => _t('Está en «$value». $where.', 'It is on "$value". $where.');
  String themeLockedWhere({required bool allThemes, required bool here}) => here
      ? (allThemes ? _t('Bloqueado en este aparato', 'Locked on this device') : _t('Bloqueado en este tema y aparato', 'Locked in this theme and device'))
      : (allThemes ? _t('Bloqueado siempre', 'Always locked') : _t('Bloqueado en este tema', 'Locked in this theme'));
  String get setupContinue => _t('Seguir', 'Continue');
  String get pageTransition => _t('Transición entre pantallas', 'Screen transition');
  String get transitionFade => _t('Fundido', 'Fade');
  String get transitionSlide => _t('Deslizar', 'Slide');
  String get transitionNone => _t('Ninguna', 'None');
  String get birthday => _t('Fecha de nacimiento', 'Date of birth');
  String get birthdayAsk => _t('¿Cuándo es tu cumpleaños?', 'When is your birthday?');
  String get setupStepBirthday => _t('Cumpleaños', 'Birthday');
  String get skipForLater => _t('Saltar y dejarlo para más tarde', 'Skip for now');
  String get birthdayHint => _t('Opcional. El día de tu cumpleaños tendrás un regalo y, con el tema dinámico, un tema especial.', 'Optional. On your birthday you get a gift and, with the dynamic theme, a special theme.');
  String get testDay => _t('Simular otro día (solo en betas)', 'Pretend it is another day (betas only)');
  String get testDayReal => _t(
        'Para ver cómo queda el tema dinámico en Navidad, en tu cumpleaños u otro día especial. Ahora usa la fecha real.',
        'To see how the dynamic theme looks at Christmas, on your birthday or another special day. Using the real date now.',
      );
  String testDaySet(String date) => _t('Simulando el $date. Solo cambia el tema dinámico.', 'Pretending it is $date. Only the dynamic theme changes.');
  String get dateDay => _t('Día', 'Day');
  String get dateMonth => _t('Mes', 'Month');
  String get dateYear => _t('Año', 'Year');
  String get dateClear => _t('Quitar', 'Clear');
  String monthName(int month) => (_es
      ? const ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']
      : const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'])[month - 1];
  String dateText(DateTime d) => _t('${d.day} de ${monthName(d.month)} de ${d.year}', '${monthName(d.month)} ${d.day}, ${d.year}');
  String get notNow => _t('Ahora no', 'Not now');
  String useTheme(String name) => _t('Usar «$name»', 'Use "$name"');
  String get savedThemes => _t('Mis temas guardados', 'My saved themes');
  String get save => _t('Guardar', 'Save');
  String get delete => _t('Borrar', 'Delete');
  String get hubUnavailable => _t('No se ha podido conectar. Prueba más tarde.', 'Could not connect. Try again later.');
  String get posterBandSetting => _t('Tipo y calidad en los pósteres', 'Type and quality on posters');
  String get posterBandSettingSubtitle =>
      _t('Una franja al pie: «Película HD», «Episodio 4K», «Programa TV»…', 'A strip at the bottom: "Movie HD", "Episode 4K", "TV show"…');
  String get reportProblem => _t('Reportar un problema', 'Report a problem');
  String get reportWhatHappens => _t('¿Qué pasa?', 'What happens?');
  String get reportSent => _t('Enviado. Lo revisaremos pronto, gracias.', 'Sent. We will look into it soon, thanks.');
  String get reportFailed =>
      _t('No se ha podido enviar. Inténtalo en un momento.', 'Could not send it. Please try again shortly.');
  String get reportNeedsFluxerLogin => _t(
        'Para reportar desde la app, entra con «Entrar con Fluxer». También puedes escribirnos desde tu cuenta.',
        'To report from the app, use “Sign in with Fluxer”. You can also write to us from your account.',
      );
  String get openSupport => _t('Abrir soporte', 'Open support');
  String get send => _t('Enviar', 'Send');
  String symptom(String key) => switch (key) {
        'wont_start' => _t('No arranca', "Won't start"),
        'buffering' => _t('Se queda cargando', 'Keeps loading'),
        'cuts' => _t('Se corta o se para', 'Cuts out or stops'),
        'bad_quality' => _t('Se ve mal o pixelado', 'Looks bad or pixelated'),
        'audio' => _t('Problemas con el sonido o los subtítulos', 'Sound or subtitle problems'),
        'lang_missing' => _t('Falta el audio o los subtítulos en mi idioma', 'Audio or subtitles in my language are missing'),
        'wrong_item' => _t('No es el capítulo o la película que dice', 'It is not the episode or movie it says'),
        _ => _t('Otra cosa', 'Something else'),
      };
  /// Comentario para el Hub de las opciones que no tiene (en español).
  static String? reportCommentFor(String key) => switch (key) {
        'lang_missing' => 'Falta el audio o los subtítulos en mi idioma',
        'wrong_item' => 'No es el capítulo o la película que dice',
        _ => null,
      };
  // Test de velocidad al reportar un corte.
  String get reportTestOffer => _t('¿Comprobamos tu conexión?', 'Shall we check your connection?');
  String get reportTestOfferHelp => _t(
        'Son unos 15 segundos. Así sabremos antes qué falla.',
        'It takes about 15 seconds and helps us find the problem sooner.',
      );
  String get reportTestRun => _t('Hacer el test', 'Run the test');
  String get reportTestSkip => _t('Enviar sin test', 'Send without the test');
  String get reportTestLow => _t('A este aparato le llega poca velocidad', 'This device is getting low speed');
  String get reportTestTight => _t('A este aparato le llega la velocidad justa', 'This device is getting barely enough speed');
  String reportTestNumbers(String gets, String? needs, {required bool sample}) => needs == null
      ? _t('Te llegan $gets.', 'You are getting $gets.')
      : sample
          ? _t('Te llegan $gets y el vídeo de prueba pide $needs.', 'You are getting $gets and the test video needs $needs.')
          : _t('Te llegan $gets y este vídeo pide $needs.', 'You are getting $gets and this video needs $needs.');
  String get reportTestAdvice => _t(
        'Prueba a reiniciar el router o a conectar el aparato por cable. Si quieres, envíanoslo igualmente y lo miramos.',
        'Try restarting the router or using a cable. You can still send it to us and we will look into it.',
      );
  String get reportTestGood => _t('Tu conexión va bien', 'Your connection is fine');
  String get reportTestGoodHelp => _t('Envíanoslo y lo miramos nosotros.', 'Send it to us and we will look into it.');
  String get reportTestFailedHelp => _t('Puedes enviar el problema igualmente.', 'You can still send the problem.');
  String get reportSendAnyway => _t('Enviar igualmente', 'Send anyway');
  String get reportTestRepeat => _t('Repetir', 'Repeat');
  String get reportTestExit => _t('Salir', 'Exit');
  String get reportOtherTitle => _t('Cuéntanos qué pasa', 'Tell us what happens');
  String get reportOtherHint => _t('Escribe aquí el problema', 'Describe the problem here');
  String sidebarUpdateTitle(String version) => _t('Versión $version disponible', 'Version $version available');
  String get connectingToFluxer => _t('Conectando con los servidores de Fluxer…', 'Connecting to Fluxer servers…');
  String get noInternet => _t('Sin conexión a internet', 'No internet connection');
  String signedInAs(String user) => _t('Sesión iniciada como $user', 'Signed in as $user');
  String get profileMenu => _t('Menú de perfil', 'Profile menu');
  String get restartToUpdate => _t('Reiniciar para actualizar', 'Restart to update');
  String get sidebarUpdateAction => _t('Pulsa para actualizar', 'Press to update');
  String get testVersion => _t('Versión de pruebas', 'Test version');
  String get remoteNoticeTitle => _t('Asistencia de Fluxer', 'Fluxer support');
  String get remoteNoticeText => _t('Un administrador está revisando la app', 'An administrator is checking the app');
  String get assistRequestTitle => _t('Asistencia remota', 'Remote assistance');
  String get assistRequestText => _t(
        'Un administrador de Fluxer pide permiso para revisar tu FluxerPlayer a distancia. Si estás de acuerdo, dile este número:',
        'A Fluxer administrator is asking for permission to check your FluxerPlayer remotely. If you agree, tell them this number:',
      );
  String get assistDeny => _t('Denegar', 'Deny');
  String get assistConnectedText => _t(
        'Un administrador de Fluxer está conectado para ayudarte. Si quieres desconectarlo, pulsa «Cerrar conexión de supervisión».',
        'A Fluxer administrator is connected to help you. To disconnect them, press "Close supervision connection".',
      );
  String get assistClose => _t('Cerrar conexión de supervisión', 'Close supervision connection');
  String get assistKeep => _t('Seguir', 'Keep');
  String basedOnMoonfin(String moonfin) => _t('Basada en Moonfin $moonfin', 'Based on Moonfin $moonfin');
  String updateToVersion(String version) => _t('Actualizar a la versión $version', 'Update to version $version');
  String get updateToVersionSubtitle => _t('Descargar e instalar la versión nueva', 'Download and install the new version');
  String get checkUpdatesSubtitle => _t('Comprobar si hay una versión nueva', 'Check whether a new version is out');
  String versionWithBase(String version, String moonfin) =>
      _t('$version · basada en Moonfin $moonfin', '$version · based on Moonfin $moonfin');
  // Mi cuenta Fluxer
  String get fluxerAccount => _t('Mi cuenta Fluxer', 'My Fluxer account');
  String get fluxerAccountSubtitle =>
      _t('Plan, saldo, invitar y diagnóstico', 'Plan, balance, invite and diagnostics');
  String get fluxerAccountUnlinked => _t(
        'Esta app no está vinculada a tu cuenta de Fluxer. Vincúlala con «Entrar con Fluxer» para ver tu plan, renovarlo y recibir avisos.',
        'This app is not linked to your Fluxer account. Link it with “Sign in with Fluxer” to see and renew your plan and get notices.',
      );
  String get fluxerPlanSection => _t('Tu plan', 'Your plan');
  String get noPlan => _t('Sin plan', 'No plan');
  String planEndsOn(DateTime d) => _t(
        'hasta el ${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}',
        'until ${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}',
      );
  String balanceLine(double v) => _t('Saldo: ${v.toStringAsFixed(2)} €', 'Balance: €${v.toStringAsFixed(2)}');
  String get availableBalance => _t('Saldo disponible', 'Available balance');
  String money(double v) => _t('${v.toStringAsFixed(2).replaceAll('.', ',')} €', '€${v.toStringAsFixed(2)}');
  /// Saldo sin «,00» si es redondo: «Saldo: 0 €», «Saldo: 3,50 €».
  String balanceShort(double v) => _t(
    'Saldo: ${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceAll('.', ',')} €',
    'Balance: €${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2)}',
  );
  String get selectProfileToContinue => _t('Selecciona un perfil para continuar', 'Pick a profile to continue');
  String balance(double v) => _t('saldo ${v.toStringAsFixed(2)} €', 'balance €${v.toStringAsFixed(2)}');
  String get renewInBrowser => _t('Abre los planes en el navegador', 'Opens the plans in your browser');
  String get renewOnPhone => _t('Escanea el código con el móvil para renovar', 'Scan the code with your phone to renew');
  String get scanWithPhone => _t('Escanéalo con la cámara del móvil:', 'Scan it with your phone camera:');
  String get inviteSection => _t('Invita y gana', 'Invite and earn');
  String get inviteTitle => _t('Tu enlace de invitación', 'Your invite link');
  String inviteHelp(num? reward) => reward != null && reward > 0
      ? _t('Por cada amigo que se apunte ganas ${reward.toStringAsFixed(2)} € de saldo.',
          'Earn €${reward.toStringAsFixed(2)} credit for every friend who joins.')
      : _t('Compártelo con tus amigos.', 'Share it with your friends.');
  String get copyInviteLink => _t('Copiar el enlace', 'Copy the link');
  String get copied => _t('Copiado', 'Copied');
  String get diagnosticSection => _t('Diagnóstico', 'Diagnostics');
  String get recordDiagnostic => _t('Grabar diagnóstico', 'Record diagnostics');
  String get recordDiagnosticHelp => _t(
        'Actívalo, reproduce el fallo y luego envíanoslo. Gasta algo más de memoria: apágalo cuando acabes.',
        'Turn it on, reproduce the problem, then send it to us. Uses a bit more memory: turn it off afterwards.',
      );
  String get sendDiagnostic => _t('Enviar diagnóstico a Fluxer', 'Send diagnostics to Fluxer');
  String get sendDiagnosticSubtitle =>
      _t('Nos ayuda a encontrar el fallo', 'Helps us find the problem');
  String get sendDiagnosticHelp => _t(
        'Mandaremos el registro de la app a Fluxer para ver qué ha pasado.',
        'We will send the app log to Fluxer to see what happened.',
      );
  String get attachDiagnostic => _t('Adjuntar el diagnóstico de la app', 'Attach the app diagnostics');
  String get fluxerSessionSection => _t('Sesión', 'Session');
  String get fluxerLogout => _t('Cerrar sesión en este aparato', 'Sign out of this device');
  String get fluxerLogoutHelp => _t(
        'Sale de tu cuenta y desvincula la app. Para volver a entrar tendrás que aceptar un código nuevo en tu cuenta de Fluxer. Úsalo si el aparato no es tuyo o lo vas a dejar.',
        'Signs you out and unlinks the app. To get back in you will need to accept a new code in your Fluxer account. Use it if the device is not yours or you are leaving it.',
      );

  // Incidencias del servidor
  String serverIncident(String name) => _t(
        'Estamos teniendo problemas con $name. Ya lo estamos arreglando: si algo no carga, inténtalo en un rato.',
        'We are having problems with $name. We are already fixing it: if something does not load, try again shortly.',
      );
  String get serverIncidentTitle => _t('Incidencia en tu servidor', 'Problem with your server');

  String get setByFluxer => _t('la fija Fluxer', 'set by Fluxer');
  String get continueWithMyAccount =>
      _t('Continuar con mi cuenta de Fluxer', 'Continue with my Fluxer account');
  String get orOtherAccount =>
      _t('o entra con otra cuenta con este código:', 'or sign in with another account using this code:');
  String get sessionFailed => _t(
        'No se ha podido abrir la sesión. Inténtalo de nuevo.',
        'Could not open the session. Please try again.',
      );
  String get hubSessionFailed => _t(
        'No se ha podido entrar con tu cuenta. Usa el código para volver a vincular la app.',
        'Could not sign in with your account. Use the code to link the app again.',
      );
  String inviteCode(String code) => _t('Tu código de invitación: $code', 'Your invite code: $code');
  String get inviteTapToCopy => _t('Pulsa para copiar el enlace.', 'Tap to copy the link.');
  String get inviteTapForQr => _t('Pulsa para ver el código QR.', 'Tap to see the QR code.');
  String get inviteCopied => _t('Enlace de invitación copiado', 'Invite link copied');
  String get portalLinkHint => _t(
        'Entrarás ya con tu cuenta. El código vale 10 minutos.',
        'You will be signed in already. The code is valid for 10 minutes.',
      );
  String get renewInBrowserSignedIn =>
      _t('Abre tu cuenta de Fluxer, ya con la sesión iniciada', 'Opens your Fluxer account, already signed in');
  String get yourSubscription => _t('TU SUSCRIPCIÓN', 'YOUR SUBSCRIPTION');
  String get subscriptionActive => _t('Activa', 'Active');
  String subscriptionEndsInDays(int days) => days <= 0
      ? _t('Caduca hoy', 'Ends today')
      : days == 1
          ? _t('Caduca mañana', 'Ends tomorrow')
          : _t('Caduca en $days días', 'Ends in $days days');
  String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  String renewsOn(DateTime d) => _t('Se renueva el ${_date(d)}', 'Renews on ${_date(d)}');
  String endsOn(DateTime d) => _t('Caduca el ${_date(d)}', 'Ends on ${_date(d)}');
  String get myAccount => _t('Mi cuenta', 'My account');
  String get choosePlan => _t('Elegir plan', 'Choose a plan');
  String get changePlan => _t('Cambiar plan', 'Change plan');
  /// Sin [date] en los planes indefinidos, que no tienen fecha de renovación.
  String renewalPrice(double v, DateTime? date) {
    final day = date == null ? null : _date(date).replaceAll('/', '-');
    return _t(
      'Saldo necesario para la próxima renovación${day == null ? '' : ' en fecha $day'}: ${money(v)}',
      'Balance needed for the next renewal${day == null ? '' : ' on $day'}: ${money(v)}',
    );
  }

  String topUpBefore(DateTime d, double missing) => _t(
        'Recarga ${money(missing)} antes del ${_date(d)}',
        'Top up ${money(missing)} before ${_date(d)}',
      );
  String get trialNotice => _t(
        'Estás en la prueba gratis. Para seguir cuando acabe, recarga saldo y elige un plan.',
        'You are on the free trial. To keep watching after it ends, top up your balance and choose a plan.',
      );
  String get noPlanNotice => _t(
        'No tienes un plan activo. Recarga saldo y elige un plan para seguir viendo.',
        'You have no active plan. Top up your balance and choose a plan to keep watching.',
      );
  // Cuentas que lleva otra persona: sin saldo ni planes.
  String get managedTrialNotice => _t(
        'Estás en la prueba gratis. Para seguir cuando acabe, habla con quien te dio el acceso.',
        'You are on the free trial. To keep watching after it ends, talk to whoever gave you access.',
      );
  String get managedNoPlanNotice => _t(
        'Tu acceso no está activo. Habla con quien te lo dio para seguir viendo.',
        'Your access is not active. Talk to whoever gave it to you to keep watching.',
      );
  String managedEndsSoon(DateTime d) => _t(
        'Tu acceso caduca el ${_date(d)}. Habla con quien te lo dio para seguir viendo.',
        'Your access ends on ${_date(d)}. Talk to whoever gave it to you to keep watching.',
      );
  String get managedTitle => _t('Tu acceso a Fluxer', 'Your Fluxer access');
  // Pantalla de entrar
  String get loginTitle => _t('Inicia sesión en Fluxer', 'Sign in to Fluxer');
  String get loginSubtitle => _t('Elige una opción para entrar', 'Choose how to sign in');
  String get relinkTitle => _t('Vuelve a entrar con Fluxer', 'Sign in with Fluxer again');
  String relinkSubtitle(String user) => _t(
        'Para seguir como $user, entra otra vez con tu cuenta de Fluxer',
        'To keep watching as $user, sign in with your Fluxer account again',
      );
  String get relinkSwitchUser => _t('Cambiar de usuario', 'Switch user');
  String get relinkSignOut => _t('Cerrar sesión', 'Sign out');
  String get autoLoginTitle => _t('Al abrir la app', 'When the app opens');
  String get autoLoginLastUser => _t('Entrar con el último usuario', 'Continue as the last user');
  String autoLoginUser(String name) => _t('Entrar como $name', 'Continue as $name');
  String get autoLoginThisUser => _t('Entrar con este usuario', 'Continue as this user');
  String get autoLoginAsk => _t('Preguntar quién va a ver', 'Ask who is watching');
  String get whoIsWatching => _t('¿Quién va a ver?', 'Who is watching?');
  String get addUser => _t('Añadir usuario', 'Add user');
  String get addShort => _t('Añadir', 'Add');
  String get removeUser => _t('Quitar este usuario', 'Remove this user');
  String removeUserConfirm(String name) => _t(
        '$name dejará de estar en este aparato. Para volver tendrá que entrar con su cuenta de Fluxer.',
        '$name will be removed from this device. Signing in with their Fluxer account brings them back.',
      );
  String get remove => _t('Quitar', 'Remove');
  String enterAs(String name) => _t('Entrar como $name', 'Continue as $name');
  String get or => _t('o', 'or');
  String get optionThisDevice => _t('En este aparato', 'On this device');
  String get optionThisDeviceHelp => _t(
        'Se abrirá la web de Fluxer en tu navegador. Entra con tu cuenta y pulsa «Dar acceso a la app».',
        'The Fluxer website will open in your browser. Sign in and tap “Give the app access”.',
      );
  String get optionWithPhone => _t('Con tu móvil', 'With your phone');
  String get optionWithPhoneTv => _t('Entra con tu móvil', 'Sign in with your phone');
  String get optionOtherDevice => _t('Desde otro aparato', 'From another device');
  String get scanQr => _t('o escanea con la cámara', 'or scan with the camera');
  String get codeCopied => _t('Código copiado', 'Code copied');
  String get tapToCopy => _t('Toca para copiar', 'Tap to copy');
  String get openLinkFailed => _t('No se ha podido abrir el navegador', 'Could not open the browser');

  // Pantalla de entrar en el ordenador: tres tarjetas.
  String get desktopLoginTitle => _t('Inicia sesión en FluxerPlayer', 'Sign in to FluxerPlayer');
  String get cardFluxerAccount => _t('Cuenta de Fluxer', 'Fluxer account');
  String get cardFluxerAccountHelp => _t(
        'Autorízate con tu cuenta de Fluxer en la web. Se abrirá tu navegador para confirmar el acceso.',
        'Authorize with your Fluxer account on the web. Your browser will open to confirm access.',
      );
  String get cardPassword => _t('Correo y contraseña', 'Email and password');
  String get cardPasswordHelp =>
      _t('Accede con el correo y la contraseña de tu cuenta de Fluxer.', 'Use the email and password of your Fluxer account.');
  String get emailField => _t('Correo', 'Email');
  String get passwordField => _t('Contraseña', 'Password');
  String get showPassword => _t('Mostrar contraseña', 'Show password');
  String get hidePassword => _t('Ocultar contraseña', 'Hide password');
  String get signIn => _t('Entrar', 'Sign in');
  String get forgotPassword => _t('¿Has olvidado la contraseña?', 'Forgot your password?');
  String get fillEmailAndPassword => _t('Escribe tu correo y tu contraseña.', 'Enter your email and password.');
  String get wrongCredentials => _t('El correo o la contraseña no son correctos.', 'Wrong email or password.');
  String get loginExpired =>
      _t('Ha pasado demasiado tiempo. Vuelve a escribir tu correo y contraseña.', 'Too much time has passed. Enter your email and password again.');
  String get passkeyOnly => _t(
        'Tu cuenta usa una passkey. Entra con «Cuenta de Fluxer»: se abrirá el navegador.',
        'Your account uses a passkey. Use “Fluxer account”: your browser will open.',
      );
  String get tooManyAttempts =>
      _t('Demasiados intentos. Espera un minuto y vuelve a probar.', 'Too many attempts. Wait a minute and try again.');
  String get signInFailed => _t('No se ha podido entrar. Inténtalo de nuevo.', 'Could not sign in. Please try again.');
  String get cardTwoFactor => _t('Código de verificación', 'Verification code');
  String twoFactorEmailHelp(String? email) => email == null
      ? _t('Te hemos enviado un código por correo. Escríbelo aquí.', 'We emailed you a code. Enter it here.')
      : _t('Te hemos enviado un código a $email. Escríbelo aquí.', 'We sent a code to $email. Enter it here.');
  String get twoFactorTotpHelp =>
      _t('Escribe el código que sale ahora en tu app de autenticación.', 'Enter the code shown now in your authenticator app.');
  String get verify => _t('Verificar', 'Verify');
  String get resendCode => _t('Reenviar código', 'Resend code');
  String get codeResent => _t('Te hemos enviado otro código', 'We sent you another code');
  String get useAuthenticatorApp => _t('Usar la app de autenticación', 'Use the authenticator app');
  String get useEmailCode => _t('Enviarme un código por correo', 'Email me a code');
  String get chooseAccountTitle => _t('Elige tu cuenta', 'Choose your account');
  String get chooseAccountHelp => _t('Tienes varias cuentas. ¿Con cuál quieres entrar?', 'You have several accounts. Which one do you want to use?');
  String get accountNoPassword => _t('Restablece su contraseña en tu cuenta de Fluxer para usarla aquí', 'Reset its password in your Fluxer account to use it here');
  String get cardOtherDevice => _t('Vincular otro dispositivo', 'Link another device');
  String get scanQrWithPhone => _t('Escanea con la cámara del móvil', 'Scan with your phone camera');
  String get orTypeCodeOnWeb => _t('o entra en la web y escribe este código:', 'or go to the website and enter this code:');
  String get clickToCopy => _t('Pulsa para copiar', 'Click to copy');
  String get openInBrowser => _t('Abrir en el navegador', 'Open in the browser');

  // Pantalla de entrar en el móvil y en la tele.
  String get openBrowserHint => _t(
        'Abrirá el navegador para autorizar la app con tu cuenta de Fluxer.',
        'Opens your browser to authorize the app with your Fluxer account.',
      );
  String get usePasswordLink => _t('Usar correo y contraseña', 'Use email and password');
  String get linkOtherDeviceLink => _t('Vincular desde otro dispositivo', 'Link from another device');
  String get otherDeviceStep => _t(
        'En el ordenador u otro móvil con tu sesión de Fluxer abierta, entra en',
        'On a computer or another phone signed in to Fluxer, go to',
      );
  String get typeThisCode => _t('y escribe este código:', 'and enter this code:');
  String get giveCode => _t(
        '¿Te lleva la cuenta otra persona? Dale este código y te dará entrada.',
        'Does someone else manage your account? Give them this code and they will let you in.',
      );
  String get linkCopied => _t('Enlace copiado', 'Link copied');
  String get tvScanHelp => _t('y acepta el acceso con tu cuenta de Fluxer', 'and allow access with your Fluxer account');
  String get tvStep => _t('En el móvil o el ordenador, entra en', 'On your phone or computer, go to');
  String get tvPasswordHint => _t(
        'Más cómodo con el móvil: vuelve atrás y escanea el código.',
        'Easier with your phone: go back and scan the code.',
      );
  String get serverMessageTitle => _t('Mensaje de Fluxer', 'Message from Fluxer');
  String get gotIt => _t('Entendido', 'Got it');
  String get noticeOpen => _t('Leer entero', 'Read it all');
  String get noticeOpenTv => _t('Pulsa OK para leerlo entero', 'Press OK to read it all');
  String serverUnreachable(String name) => _t(
        'Acceso aceptado, pero no se ha podido conectar con $name. Inténtalo de nuevo.',
        'Access granted, but $name could not be reached. Please try again.',
      );

  // Tu año en Fluxer (Mi cuenta Fluxer).
  String get yearInFluxer => _t('Tu año en Fluxer', 'Your year in Fluxer');
  String get yearInFluxerSubtitle => _t('Cuánto has visto, tus favoritas y más', 'How much you watched, your favorites and more');
  String get yearInFluxerFailed =>
      _t('No se ha podido abrir. Inténtalo en un momento.', 'Could not open it. Please try again shortly.');

  // Salvapantallas.
  String get screensaverStyle => _t('Elegir salvapantallas', 'Choose screensaver');
  String get screensaverTry => _t('Probar salvapantallas', 'Try screensaver');
  String screensaverTrySubtitle({required bool tv}) => tv
      ? _t('Pulsa cualquier botón para salir', 'Press any button to exit')
      : _t('Mueve el ratón o pulsa una tecla para salir', 'Move the mouse or press a key to exit');
  String get screensaverDigitalClock => _t('Reloj digital', 'Digital clock');
  String get screensaverVideos => _t('Vídeos', 'Videos');
  String get screensaverCategory => _t('Categoría', 'Category');
  String get screensaverVideo => _t('Vídeo', 'Video');

  // Test de rendimiento.
  String get performanceTest => _t('Test de rendimiento', 'Performance test');
  String get performanceSubtitle => _t('Comprueba lo rápido que es este aparato', 'Check how fast this device is');
  String get performanceIntro => _t(
        'Mide lo rápido que es este aparato moviendo la app y te da una puntuación: no hay máximo, cuanto más alta mejor. Tarda unos 20 segundos.',
        'Measures how fast this device runs the app and gives it a score: there is no maximum, the higher the better. Takes about 20 seconds.',
      );
  String get performanceStart => _t('Empezar', 'Start');
  String get performanceGraphicsNow => _t('Moviendo la pantalla…', 'Moving the screen…');
  String get performanceCpuNow => _t('Probando el procesador…', 'Testing the processor…');
  String get performanceMemoryNow => _t('Probando la memoria…', 'Testing the memory…');
  String get performanceDontLeave => _t('No toques nada', 'Do not touch anything');
  String get performanceStopped => _t('El test no ha llegado al final.', 'The test did not finish.');
  String performanceLast(String score) => _t('La última vez: $score', 'Last time: $score');
  String get performancePoints => _t('puntos', 'points');
  String get performanceGreat => _t('La app va muy fluida', 'The app runs very smoothly');
  String get performanceGreatHelp => _t('A este aparato le sobra para moverla.', 'This device handles it with room to spare.');
  String get performanceFine => _t('La app va bien', 'The app runs well');
  String get performanceFineHelp => _t('Puede dar algún tirón en las pantallas más cargadas.', 'It may stutter a little on the busiest screens.');
  String get performancePoor => _t('A este aparato le cuesta', 'This device struggles');
  String get performancePoorHelp => _t(
        'Irá mejor si apagas «Animaciones y efectos» en Ajustes → FluxerPlayer.',
        'It will run better if you turn off “Animations and effects” in Settings → FluxerPlayer.',
      );
  String get performanceUhd => _t('Vídeo 4K', '4K video');
  String get performanceUhdYes => _t('Puede con él', 'Supported');
  String get performanceUhdNo => _t('No puede', 'Not supported');
  String get performanceGraphics => _t('Pantalla', 'Screen');
  String get performanceCpu => _t('Procesador', 'Processor');
  String get performanceMemory => _t('Memoria', 'Memory');

  // Test de velocidad (Mi cuenta Fluxer).
  String get speedTest => _t('Test de velocidad', 'Speed test');
  String get speedTestSection => _t('Conexión', 'Connection');
  String get speedTestSubtitle => _t(
        'Comprueba si a este aparato le llega bien lo que ves',
        'Check whether this device gets what you watch smoothly',
      );
  String get speedTestIntro => _t(
        'Elige algo que hayas visto: se descarga un trozo de ese mismo archivo desde tu servidor y te decimos si a este aparato le llega de sobra, justo o no le llega. Tarda unos 15 segundos.',
        'Pick something you watched: a piece of that same file is downloaded from your server and we tell you whether this device gets it with room to spare, just enough or not enough. Takes about 15 seconds.',
      );
  String speedTestPick(int days) => _t('Lo que has visto estos $days días', 'What you watched in the last $days days');
  String get speedTestSample => _t('Probar con el vídeo de prueba', 'Test with the sample video');
  String get speedTestUnavailable =>
      _t('El test de velocidad no está disponible ahora mismo.', 'The speed test is not available right now.');
  String get speedTestLatency => _t('Midiendo la respuesta del servidor…', 'Measuring server response…');
  String get speedTestDownloading => _t('Descargando de tu servidor…', 'Downloading from your server…');
  String get speedTestSending => _t('Calculando el resultado…', 'Working out the result…');
  String get speedTestDontLeave => _t('No salgas de esta pantalla', 'Stay on this screen');
  String get speedTestAgain => _t('Hacer otra prueba', 'Run another test');
  String get speedTestFailed => _t('No se ha podido medir', 'Could not measure');
  String get speedTestDone => _t('Prueba hecha', 'Test done');
  String get verdictPlenty => _t('Te llega de sobra', 'Plenty of speed');
  String get verdictPlentyHelp => _t(
        'Este aparato recibe el vídeo con margen: se debería ver sin cortes.',
        'This device receives the video with room to spare: it should play without stalls.',
      );
  String get verdictTight => _t('Te llega justo', 'Just enough');
  String get verdictTightHelp => _t(
        'Puede pararse a ratos en las escenas con más movimiento. Si puedes, conecta el aparato por cable o acércalo al router.',
        'It may stall now and then in busy scenes. If you can, use a cable or move closer to the router.',
      );
  String get verdictInsufficient => _t('No te llega', 'Not enough');
  String get verdictInsufficientHelp => _t(
        'Tu conexión en este aparato no llega a lo que pide este archivo: se parará a menudo. Prueba por cable, acércate al router o revisa tu conexión. Si sigue igual, escríbenos desde Soporte.',
        'Your connection on this device is below what this file needs: it will stall often. Try a cable, move closer to the router or check your connection. If it persists, contact Support.',
      );
  String get speedAverage => _t('Velocidad media', 'Average speed');
  String speedNeeded(String? quality) =>
      quality == null ? _t('Lo que pide el archivo', 'What the file needs') : _t('Lo que pide el archivo ($quality)', 'What the file needs ($quality)');
  String get speedMinMax => _t('Mínima / máxima', 'Min / max');
  String get speedLatency => _t('Respuesta del servidor', 'Server response');
  String get speedServer => _t('Lo que da tu servidor ahora', 'What your server gives now');

  // Recargar saldo (fluxer_recharge_screen.dart), con los textos del portal.
  String get recharge => _t('Recargar saldo', 'Top up balance');
  String get paymentsSection => _t('Saldo', 'Balance');
  String get rechargeSubtitle => _t('PayPal o Bizum, con un código en el concepto', 'PayPal or Bizum, with a code in the reference');
  String get rechargeUnavailable =>
      _t('No se puede recargar desde la app ahora mismo. Inténtalo en un rato.', 'Topping up from the app is not available right now. Try again later.');
  String get rechargeIntro => _t(
        'Elige cómo vas a pagar y te daremos los datos y un código, que tendrás que poner como concepto o asunto del pago. El pago lo haces tú desde la app de tu banco (Bizum) o desde PayPal; en cuanto llegue con ese código, el saldo se suma solo.',
        'Choose how you will pay and we will give you the details and a code to put as the payment reference. You make the payment yourself from your bank app (Bizum) or PayPal; as soon as it arrives with that code, the balance is added automatically.',
      );
  String get rechargeNoMethods => _t('No hay ningún método de pago disponible ahora mismo.', 'No payment method is available right now.');
  String get rechargeHowMuch => _t('¿Cuánto quieres recargar?', 'How much do you want to top up?');
  String get enterAmount => _t('Escribir la cantidad', 'Enter the amount');
  String rechargePlanPrices(String prices) => _t('Lo que valen los planes: $prices.', 'What the plans cost: $prices.');
  String planDuration(int value, String unit) => switch (unit) {
        'months' => _t(value == 1 ? '1 mes' : '$value meses', value == 1 ? '1 month' : '$value months'),
        'years' => _t(value == 1 ? '1 año' : '$value años', value == 1 ? '1 year' : '$value years'),
        _ => _t(value == 1 ? '1 día' : '$value días', value == 1 ? '1 day' : '$value days'),
      };
  String get amountEuros => _t('Importe', 'Amount');
  String sendTo(String? method) => _t('Envía a${method == null ? '' : ' ($method)'}:', 'Send to${method == null ? '' : ' ($method)'}:');
  String sendAmountTo(double amount, String? method) => _t(
        'Envía ${amount.ceil()} € a${method == null ? '' : ' ($method)'}:',
        'Send €${amount.ceil()} to${method == null ? '' : ' ($method)'}:',
      );
  String get putThisConcept =>
      _t('Pon este número como concepto o asunto del pago:', 'Put this number as the payment reference:');
  String get conceptWhy => _t('Así sabremos que el ingreso es tuyo.', 'That is how we know the payment is yours.');
  String get rechargePaid => _t('He pagado o voy a pagar ahora', 'I have paid or am paying now');
  String get rechargeSelfPay => _t(
        'La app no cobra nada: el pago lo haces tú desde PayPal o tu banco.',
        'The app does not charge anything: you pay from PayPal or your bank.',
      );
  String get rechargeWaiting => _t('Esperando a que llegue tu pago…', 'Waiting for your payment…');
  String get rechargeWaitingHelp => _t(
        'Si pones bien el código, suele llegar en un momento. Lo comprobamos solos: puedes dejar esta pantalla abierta o salir, el saldo se sumará igual.',
        'With the right code it usually arrives in a moment. We check by ourselves: you can keep this screen open or leave, the balance will be added anyway.',
      );
  String get rechargeLate => _t(
        'Aún no nos ha llegado tu pago. Si ya lo has hecho, escríbenos por Telegram y lo miramos.',
        'Your payment has not arrived yet. If you have already paid, message us on Telegram and we will check.',
      );
  String get rechargeRejected => _t(
        'No hemos podido confirmar esta recarga. Escríbenos por Telegram y lo miramos.',
        'We could not confirm this top-up. Message us on Telegram and we will check.',
      );
  String get supportTelegram => _t('Soporte por Telegram', 'Telegram support');
  String get supportTelegramHelp => _t('Se abre el chat con Fluxer', 'Opens the chat with Fluxer');
  String get supportTelegramTv => _t('Escanea el QR con el móvil', 'Scan the QR with your phone');
  String get rechargeLeave => _t('Salir', 'Leave');
  String get rechargeLeaveHelp => _t('El saldo se sumará igual cuando llegue', 'The balance will be added when it arrives');
  String get rechargeDone => _t('¡Recarga recibida!', 'Top-up received!');
  String rechargeDoneAmount(double v) =>
      _t('¡Recibidos ${v.toStringAsFixed(2)} €!', '€${v.toStringAsFixed(2)} received!');
  String get rechargeDoneHelp => _t(
        'Ya está en tu saldo. Si tu plan se renueva solo, se cobrará de ahí.',
        'It is in your balance. If your plan renews automatically, it will be charged from there.',
      );
  String get retry => _t('Reintentar', 'Retry');

  // Cuando algo no se ha podido cargar (hub/fluxer_trouble.dart).
  String get troubleOffline => _t(
        'No hay conexión a internet. Revisa la wifi o el cable: en cuanto vuelva, seguimos.',
        'There is no internet connection. Check the Wi-Fi or the cable: we will carry on as soon as it is back.',
      );
  String get troubleUpdating => _t(
        'Estamos actualizando Fluxer. Suele tardar un momento: en cuanto termine, seguimos.',
        'We are updating Fluxer. It usually takes a moment: we will carry on as soon as it is done.',
      );
  String get troubleReady => _t('Ya está. Puedes seguir.', 'All set. You can carry on.');
  String get troubleContinue => _t('Continuar', 'Continue');

  // Actualizar desde la app en Android (update/fluxer_android_update.dart).
  String updateDownloading(String version) => _t('Descargando FluxerPlayer $version', 'Downloading FluxerPlayer $version');
  String get updatePreparing => _t('Preparando la descarga…', 'Preparing the download…');
  String get updateInstalling => _t('Preparando la instalación…', 'Preparing the installation…');
  String get updateInstallHint => _t(
        'Al terminar, si Android lo pide, pulsa «Actualizar». La primera vez te pedirá permitir que FluxerPlayer instale apps. La app se cerrará para actualizarse.',
        'When it finishes, tap “Update” if Android asks. The first time it will ask you to allow FluxerPlayer to install apps. The app will close to update.',
      );
  String get updateNoSpaceTitle => _t('Falta espacio para actualizar', 'Not enough space to update');
  String updateNoSpaceText(int mb) => _t(
        'Libera unos $mb MB en el aparato (borra alguna app o su caché) y vuelve a intentarlo.',
        'Free up about $mb MB on the device (remove an app or clear its cache) and try again.',
      );
  String get updateTryAnyway => _t('Intentar igualmente', 'Try anyway');
  String get updateFailed => _t(
        'No se ha podido descargar o abrir la actualización. Inténtalo de nuevo en un rato.',
        'Could not download or open the update. Please try again later.',
      );
  String get cancel => _t('Cancelar', 'Cancel');
  String get accept => _t('Aceptar', 'OK');
  String get restore => _t('Restaurar', 'Restore');
  String get rowStyleLocked => _t('El estilo de esta fila lo fija Fluxer.', 'Fluxer sets the style of this row.');
  String get rowCantRemove => _t('Esta fila no se puede quitar.', 'This row can’t be removed.');
  String get rowCantMove => _t('Esta fila no se puede mover.', 'This row can’t be moved.');
  String get restoreRow => _t('Restaurar esta fila', 'Restore this row');
  String get restoreRowSubtitle => _t('Vuelve a como viene por defecto.', 'Back to how it comes by default.');
  String get restoreHome => _t('Restaurar el inicio', 'Restore Home');
  String get restoreHomeSubtitle => _t(
        'Las filas, su orden y su estilo, como vienen por defecto.',
        'Rows, their order and style, as they come by default.',
      );
  String get restoreHomeConfirm => _t(
        'Se quitan las filas que has añadido y vuelven las que quitaste, con el orden y el estilo de siempre.',
        'Rows you added go away and the ones you removed come back, with the usual order and style.',
      );

  // Pantalla de actualizar al abrir la app (update/fluxer_update_gate.dart).
  String get updateScreenTitle => _t('Hay una versión nueva', 'A new version is available');
  String updateScreenBody(String version) => _t(
        'FluxerPlayer $version ya está disponible. Actualiza para tener las últimas mejoras.',
        'FluxerPlayer $version is available. Update to get the latest improvements.',
      );
  String get updateNow => _t('Actualizar', 'Update');
  /// «Actualizar a la beta 4» o «Actualizar a la versión 1.7.0».
  String updateToRelease(String version) {
    final beta = RegExp(r'-beta\.(\d+)$').firstMatch(version)?.group(1);
    return beta != null
        ? _t('Actualizar a la beta $beta', 'Update to beta $beta')
        : _t('Actualizar a la versión $version', 'Update to version $version');
  }
  // Poco espacio libre en el aparato.
  String get lowSpaceTitle => _t('Queda poco espacio', 'Low on space');
  String lowSpaceBody(int mb, {required bool tv}) => _t(
        'A tu ${tv ? 'tele' : 'móvil o tableta'} le quedan $mb MB libres. Borra aplicaciones que no uses para que todo funcione bien.',
        'Your ${tv ? 'TV' : 'phone or tablet'} has $mb MB free. Delete apps you do not use so everything works well.',
      );
  // Actualizar desde el control remoto del Hub: aviso antes de instalar.
  String get updateRemoteNoticeTitle => _t('Actualizando FluxerPlayer', 'Updating FluxerPlayer');
  String get updateRemoteNoticeBody => _t(
        'En unos segundos la app se cerrará un momento para instalar la versión nueva y se volverá a abrir sola.',
        'In a few seconds the app will close for a moment to install the new version and will open again by itself.',
      );
  String get updateInstallSubtitle => _t('Instalar la versión nueva', 'Install the new version');
  String updateDownloadingPercent(int percent) => _t('Descargando… $percent %', 'Downloading… $percent %');
  /// «Descargando la beta 4» o «Descargando la versión 1.7.0».
  String updateDownloadingRelease(String version) {
    final beta = RegExp(r'-beta\.(\d+)$').firstMatch(version)?.group(1);
    return beta != null
        ? _t('Descargando la beta $beta', 'Downloading beta $beta')
        : _t('Descargando la versión $version', 'Downloading version $version');
  }
  String updateMbOf(int done, int total) => _t('$done de $total MB', '$done of $total MB');
  String get updateOnDevice => _t('Ya en tu aparato', 'Already on your device');
  String get updateDownloaded => _t('Descargado', 'Downloaded');
  String get updateToDownload => _t('Por descargar', 'Left to download');
  // Versión mínima (update/fluxer_min_version.dart).
  String get minVersionTitle => _t('Hay que actualizar FluxerPlayer', 'FluxerPlayer needs updating');
  String minVersionBody(String minimum, String current, String? latest) => _t(
        'Para seguir usando la app necesitas como mínimo la versión $minimum. Tienes la $current.'
            '${latest == null ? '' : '\nSe instalará la última, la $latest.'}',
        'To keep using the app you need at least version $minimum. You have $current.'
            '${latest == null ? '' : '\nThe latest one, $latest, will be installed.'}',
      );
  String get minVersionSearching => _t('Buscando la versión nueva…', 'Looking for the new version…');
  String get minVersionFailed => _t('No se ha podido actualizar sola.', 'It could not update by itself.');
  String get updateApplying => _t('Preparando la instalación…', 'Getting the installation ready…');
  String get updateInstallingNow => _t(
        'Instalando… La app se cerrará y se volverá a abrir sola.',
        'Installing… The app will close and open again by itself.',
      );
  String get updateSlow => _t(
        'Está tardando más de lo normal. Puedes esperar o usar el instalador de Android.',
        'This is taking longer than usual. You can wait or use the Android installer.',
      );
  String get updateUseAndroidInstaller => _t('Usar el instalador de Android', 'Use the Android installer');
  String get updateKeepInBackground => _t('Seguir en segundo plano', 'Continue in the background');
  String get close => _t('Cerrar', 'Close');
  String updateInBackground(String version) => _t(
        'La versión $version se está descargando. Cuando esté lista verás el botón para actualizar.',
        'Version $version is downloading. An update button will appear when it is ready.',
      );
  // Cómo se actualiza (Ajustes y asistente): fluxer_auto_install.dart.
  String get updateModeTitle => _t('Actualizaciones', 'Updates');
  String get updateModeAlways => _t('Siempre actualizado (recomendado)', 'Always up to date (recommended)');
  String get updateModeAlwaysHint => _t(
        'FluxerPlayer se actualiza solo al abrirse, sin que tengas que hacer nada.',
        'FluxerPlayer updates itself when it opens, without you doing anything.',
      );
  String get updateModeManual => _t('Actualizar yo', 'Update myself');
  String get updateModeManualHint => _t(
        'Te avisaremos cuando haya una versión nueva y tú decides cuándo instalarla. Algunas actualizaciones serán obligatorias para seguir usando la app.',
        'We will let you know when there is a new version and you decide when to install it. Some updates will be required to keep using the app.',
      );
  // Pantalla de carga (fluxer_startup_update.dart).
  String get startupCheckingUpdate => _t('Comprobando actualizaciones…', 'Checking for updates…');
  String startupDownloadingUpdate(int? percent) => percent == null
      ? _t('Descargando actualización…', 'Downloading update…')
      : _t('Descargando actualización… $percent %', 'Downloading update… $percent %');
  String get startupApplyingUpdate => _t('Aplicando actualización…', 'Applying update…');
  String get startupConnecting => _t('Conectando con los servidores…', 'Connecting to the servers…');
  String get startupSkipUpdate => _t('Entrar sin esperar', 'Continue without waiting');
  // Con la app abierta, antes de reiniciarse con la versión nueva.
  String get updateAutoNoticeBody => _t(
        'En unos segundos la app se reiniciará un momento con la versión nueva.',
        'In a few seconds the app will restart for a moment with the new version.',
      );
  String get betaUpdates => _t('Recibir versiones beta', 'Get beta versions');
  String get betaUpdatesSubtitle => _t(
        'Prueba las novedades antes que nadie. Pueden tener fallos.',
        'Try new features first. They may have bugs.',
      );

  // Vista de Favoritos de Fluxer.
  String favoritesCount(int n) => _t(n == 1 ? '1 título' : '$n títulos', n == 1 ? '1 title' : '$n titles');
  String get favTabAll => _t('Todo', 'All');
  String get favTabMovies => _t('Películas', 'Movies');
  String get favTabSeries => _t('Series', 'Shows');
  String get favStatusAll => _t('Todos', 'All');
  String get favStatusPending => _t('Pendientes', 'To watch');
  String get favStatusWatched => _t('Vistas', 'Watched');
  String favSort(String by) => _t('Orden: $by', 'Sort: $by');
  String get favSeeAll => _t('Ver todo', 'See all');
  String favNextUp(String episode) => _t('Siguiente: $episode', 'Next: $episode');
  String favRemaining(int n) => _t(
        n == 1 ? 'Te queda 1 episodio' : 'Te quedan $n episodios',
        n == 1 ? '1 episode left' : '$n episodes left',
      );
  String get favNothingPending => _t('No tienes nada pendiente en favoritos.', 'Nothing left to watch in your favorites.');
  String get favNothingWatched => _t('Aún no has visto nada de tus favoritos.', 'You have not watched any of your favorites yet.');
  String get favViewFluxer => _t('Vista Fluxer', 'Fluxer view');
  String get favViewHome => _t('Vista de inicio', 'Home view');
  String get favViewLibrary => _t('Vista de biblioteca', 'Library view');
  String get kidsAccountTitle => _t('Fluxer Kids', 'Fluxer Kids');
  String get kidsAccountSubtitle => _t('Esta cuenta es de Fluxer Kids', 'This is a Fluxer Kids account');
  String get kidsAccountInfo => _t(
        'La edad máxima y el PIN de adulto se cambian en la web de Fluxer.',
        'The age limit and the adult PIN are changed on the Fluxer website.',
      );
  String get kidsNoPinTitle => _t('Falta el PIN de adulto', 'No adult PIN yet');
  String get kidsNoPin => _t(
        'Pide a un adulto que ponga un PIN en la web de Fluxer. Mientras no lo haya, cerrar sesión no está protegido.',
        'Ask an adult to set a PIN on the Fluxer website. Until then, signing out is not protected.',
      );
  String get kidsContinue => _t('Continuar', 'Continue');
  String favGroup(FavoriteTypeFilter type) => switch (type) {
        FavoriteTypeFilter.movie => _t('Películas', 'Movies'),
        FavoriteTypeFilter.series => _t('Series', 'Shows'),
        FavoriteTypeFilter.episode => _t('Episodios', 'Episodes'),
        FavoriteTypeFilter.person => _t('Personas', 'People'),
        FavoriteTypeFilter.musicVideo => _t('Vídeos musicales', 'Music Videos'),
        FavoriteTypeFilter.musicAlbum => _t('Álbumes', 'Albums'),
        FavoriteTypeFilter.musicArtist => _t('Artistas', 'Artists'),
        FavoriteTypeFilter.audio => _t('Canciones', 'Songs'),
        FavoriteTypeFilter.collection => _t('Colecciones', 'Collections'),
        FavoriteTypeFilter.all => _t('Todo', 'All'),
        FavoriteTypeFilter.watchlist => _t('Mi lista', 'Watchlist'),
      };
}

/// Nombre del usuario para la barra inferior: la primera palabra, recortada a
/// 8 letras. Null si no hay nombre (sale «You»).
String? fluxerShortUserName(String? name) {
  final first = (name ?? '').trim().split(RegExp(r'\s+')).first;
  if (first.isEmpty) return null;
  final chars = first.characters;
  return chars.length <= 8 ? first : '${chars.take(7)}…';
}
