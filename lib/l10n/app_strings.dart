class AppStrings {
  static const Map<String, Map<String, String>> _translations = {
    'fr': {
      // Navigation
      'nav.profile': 'Profil',
      'view.showGrid': 'Afficher en grille',
      'view.showList': 'Afficher en liste',
      'nav.series': 'Séries',
      'nav.films': 'Films',
      'nav.explore': 'Explorer',

      // Common
      'common.ok': 'OK',
      'common.cancel': 'Annuler',
      'common.save': 'Enregistrer',
      'common.delete': 'Supprimer',
      'common.reset': 'Réinitialiser',
      'common.apply': 'Appliquer',
      'common.filters': 'FILTRES',
      'common.sortBy': 'Trier par',
      'common.edit': 'Modifier',
      'common.change': 'Changer',
      'common.done': 'Terminé',
      'common.retry': 'Réessayer',
      'common.loadMore': 'Charger plus',
      'common.chooseFile': 'Choisir le fichier zip',
      'common.yes': 'Oui',
      'common.no': 'Non',

      // Sort options
      'sort.lastActivity': 'Dernier visionnage',
      'sort.lastAdded': 'Dernier ajout',
      'sort.alphabetical': 'Ordre alphabétique',

      // Filter options
      'filter.all': 'Tous',
      'filter.watching': 'En cours',
      'filter.completed': 'Vu',
      'filter.notStarted': 'Pas commencé',
      'filter.progress': 'Avancement',
      'filter.favorites': 'Favoris',
      'filter.seriesAll': 'Tout',
      'filter.seriesInProgress': 'Vos séries en cours',
      'filter.seriesNotStarted': "N'a pas encore commencé",
      'filter.seriesUpToDate': 'À jour',
      'filter.seriesCompleted': 'Terminé',
      'filter.seriesCancelled': 'Annulées',
      'filter.filmsAll': 'Tous',
      'filter.filmsWatched': 'Vu',
      'filter.filmsUnwatched': 'Non vu',

      // Group labels
      'group.inProgress': 'EN COURS',
      'group.notStarted': 'PAS COMMENCÉ',
      'group.upToDate': 'À JOUR',
      'group.completed': 'TERMINÉ',
      'group.cancelled': 'ANNULÉE',
      'group.watched': 'VU',
      'group.notWatched': 'PAS VU',

      // Series
      'series.toWatch': 'EN COURS',
      'series.upcoming': 'À VENIR',
      'series.watchHistory': 'HISTORIQUE DE VISIONNAGE',
      'series.showHistory': 'Voir l\'historique',
      'series.notWatching': 'PAS REGARDÉ DEPUIS UN MOMENT',
      'series.notStarted': 'PAS COMMENCÉ',
      'series.statusOngoing': 'En cours',
      'series.statusEnded': 'Terminée',
      'series.statusCancelled': 'Annulée',
      'celebrate.seriesCompleted': 'Série terminée !',
      'series.allCaughtUp': 'Tu es à jour.',
      'series.trackShow': 'Ajoutez une série depuis Explorer pour la voir ici.',
      'series.upcomingEmpty': 'Aucun épisode prévu pour le moment.',

      // Rewatch
      'rewatch.section': 'EN REVISIONNAGE',
      'rewatch.nth': '{n}e visionnage',
      'rewatch.label': 'Revisionnage',
      'rewatch.newEpisode': 'NOUVEL ÉPISODE',
      'rewatch.start': 'Revoir la série',
      'rewatch.startFrom': 'Revoir la série depuis…',
      'rewatch.fromStart': 'Le début',
      'rewatch.resume': 'Là où tu en es',
      'rewatch.resumeCount': '{n} épisode déjà marqué comme revu',
      'rewatch.resumeCounts': '{n} épisodes déjà marqués comme revus',
      'rewatch.progress': '{done} épisodes revus sur {total}',
      'rewatch.suggest': 'Tu revois cette série ?',
      'rewatch.follow': 'SUIVRE',
      'rewatch.stop': 'Arrêter',
      'rewatch.stopTitle': 'Arrêter le revisionnage ?',
      'rewatch.stopBody': 'Les épisodes déjà revus restent comptés. Ta progression normale ne change pas.',
      'rewatch.keepGoing': 'Continuer',
      'rewatch.previousTitle': 'Marquer les épisodes précédents ?',
      'rewatch.previousBody': 'Veux-tu aussi marquer comme revus les épisodes précédents de la saison ?',
      'rewatch.uncheckSeasonTitle': 'Décocher la saison ?',
      'rewatch.uncheckSeasonBody': 'Ses épisodes repasseront dans « à revoir ».',
      'rewatch.uncheck': 'Décocher',
      'rewatch.checkAllTitle': 'Tout marquer comme revu ?',
      'rewatch.checkAllBody': 'Il reste {n} épisodes à revoir. Le revisionnage sera terminé.',
      'rewatch.checkAll': 'Tout marquer',
      'rewatch.finished': 'Revisionnage terminé !',
      'rewatch.timesWatched': 'Vue {n} fois',
      'rewatch.saveFailed': 'Échec de la sauvegarde. Réessaie.',
      'rewatch.includedTime': 'Dont {time} de revisionnage',
      'profile.seriesRewatched': 'Séries revues',

      // Films
      'films.toWatch': 'À VOIR',
      'films.nothingToWatch': 'Aucun titre ne correspond à ce filtre.',
      'films.trackMovie': 'Ajoute un film depuis Explorer pour le voir ici.',

      // Profile
      'profile.stats': 'Temps devant l\'écran',
      'profile.lists': 'Mes listes',
      'profile.createList': 'CRÉER UNE LISTE',
      'profile.friends': 'Amis',
      'profile.import': 'Importer depuis TV Time',
      'profile.signOut': 'Se déconnecter',
      'profile.user': 'Utilisateur',
      'profile.seriesWatched': 'séries vues',
      'profile.filmsWatched': 'films vus',
      'profile.episodesWatched': 'épisodes vus',
      'profile.timeSpentSeries': 'Séries',
      'profile.timeSpentFilms': 'Films',
      'profile.editProfile': 'MODIFIER',
      'profile.series': 'Séries',
      'profile.seriesFavorite': 'Séries préférées',
      'profile.films': 'Films',
      'profile.filmsFavorite': 'Films préférés',

      // Friends
      'friends.title': 'Amis',
      'friends.addFriend': 'Email de l\'ami à ajouter',
      'friends.addButton': 'Lier',
      'friends.removeButton': 'Retirer',
      'friends.placeholder': 'Ajoutez un ami par email...',
      'friends.viewProfile': 'CONSULTER',

      // Media detail
      'media.markAs': 'Marquer comme...',
      'media.notWatched': 'Pas vu',
      'media.watchedOnce': 'Vu une fois',
      'media.watchedNotWatched': 'Vu/Pas encore vu',
      'media.watching': 'VISIONNAGE',
      'media.addToLibrary': 'AJOUTER LE FILM',
      'media.addToList': 'Ajouter à une liste',
      'media.removeFromLibrary': 'Retirer de la bibliothèque',
      'media.couldNotLoad': 'Impossible de charger ce film.',

      // Login
      'login.tagline': 'Suis ce que tu regardes',
      'login.signInWithGoogle': 'Se connecter avec Google',
      'login.failed': 'Connexion impossible. Réessaie.',

      // Settings
      'settings.title': 'Paramètres',
      'settings.appearance': 'Apparence',
      'settings.general': 'Général',
      'settings.data': 'Données',
      'settings.account': 'Compte',
      'settings.theme': 'Thème',
      'settings.themeLight': 'Clair',
      'settings.themeDark': 'Sombre',
      'settings.themeAuto': 'Auto',
      'settings.language': 'Langue',
      'settings.languageFrench': 'Français',
      'settings.languageEnglish': 'Anglais',
      'settings.notifications': 'Notifications',
      'settings.notificationsDesc': 'Notifications pour les nouveaux épisodes',
      'settings.exportLibrary': 'Exporter ma bibliothèque',
      'settings.exportLibraryDesc': 'Génère un fichier CSV de tes séries et films',
      'settings.exportInProgress': 'Génération du fichier…',
      'settings.exportSuccess': 'Bibliothèque exportée',
      'settings.exportError': "Échec de l'export. Réessaie.",
      'settings.exportEmpty': 'Ta bibliothèque est vide.',
      'settings.clearCache': 'Vider le cache',
      'settings.clearCacheDesc': 'Supprime les données TMDB en cache',
      'settings.logout': 'Déconnexion',
      'settings.logoutConfirm': 'Déconnexion ?',
      'settings.logoutDesc': 'Tu vas être déconnecté de ton compte.',
      'settings.clearCacheConfirm': 'Vider le cache ?',
      'settings.clearCacheConfirmDesc':
          'Cela supprimera les données TMDB en cache. Tu pourras les recharger.',
      'settings.cacheClear': 'Cache vidé',

      // Surprends-moi
      'surprise.cardTitle': 'Surprends-moi ce soir',
      'surprise.cardSubtitle': 'On choisit pour toi',
      'surprise.title': 'Ce soir, tu regardes...',
      'surprise.watch': "C'est parti",
      'surprise.reroll': 'Une autre suggestion',
      'surprise.empty': 'Rien à te proposer, tout est déjà vu !',
      'surprise.notFound': 'Impossible de charger la suggestion.',

      // Comparaison amis
      'compare.cardTitle': 'Comparer nos bibliothèques',
      'compare.title': 'Comparaison',
      'compare.you': 'Toi',
      'compare.episodes': 'Épisodes vus',
      'compare.movies': 'Films vus',
      'compare.commonTitles': 'EN COMMUN',
      'compare.noCommon': 'Aucune série ou film en commun pour le moment.',
      'compare.error': 'Impossible de charger la comparaison.',

      // Récap annuel
      'recap.cardTitle': 'Récap {year}',
      'recap.cardSubtitle': 'Ton année en un coup d\'œil',
      'recap.introTitle': 'Ton année {year} sur Showtime',
      'recap.episodesWatched': 'épisodes regardés',
      'recap.moviesWatched': 'films regardés',
      'recap.watchTimeHours': 'heures passées devant l\'écran',
      'recap.watchTimeDays': 'jours passés devant l\'écran',
      'recap.topShow': 'Ta série de l\'année',
      'recap.showsCompleted': 'séries terminées',
      'recap.itemsAdded': 'ajoutés à ta bibliothèque',
      'recap.outro': 'À l\'année prochaine !',
      'recap.error': 'Impossible de générer le récap.',
      'recap.empty': 'Pas assez d\'activité cette année pour un récap.',

      // Export CSV
      'export.type': 'Type',
      'export.title': 'Titre',
      'export.status': 'Statut',
      'export.addedAt': 'Ajoutée le',
      'export.favorite': 'Favori',
      'export.completed': 'Terminé',
      'export.episodesWatched': 'Épisodes vus',
      'export.episodesTotal': 'Épisodes totaux',
      'export.rewatches': 'Revisionnages',
      'export.tv': 'Série',
      'export.movie': 'Film',
      'export.statusWatching': 'En cours',
      'export.statusCompleted': 'Terminé',
      'export.statusPlanToWatch': 'À voir',

      // Explorer
      'explorer.trending': 'Tendances',
      'explorer.popular': 'Populaire',
      'explorer.topRated': 'Meilleur classement',
      'explorer.search': 'Rechercher un film, une série...',
      'explorer.noResults': 'Aucun résultat.',
      'explorer.browseAllSeries': 'SÉRIES',
      'explorer.browseAllMovies': 'FILMS',
      'explorer.allSeries': 'Toutes les séries',
      'explorer.allMovies': 'Tous les films',
      'explorer.bestSeriesForYou': 'Meilleures séries pour toi',
      'explorer.seriesTrending': 'Séries tendance',
      'explorer.popularInYourCountry': 'Populaire dans ton pays',
      'explorer.moviesTrending': 'Films tendance',
      'explorer.popularMovies': 'Films populaires',
      'explorer.series': 'Séries',
      'explorer.movie': 'Film',
      'explorer.searchFailed':
          'Search failed. Check your connection and try again.',

      // List operations
      'list.rename': 'Renommer la liste',
      'list.createNew': 'Nouvelle liste',
      'list.delete': 'Supprimer la liste ?',
      'list.deleteConfirm': 'sera définitivement supprimée.',
      'list.empty': 'Cette liste est vide.',
      'list.items': 'élément(s)',
      'list.title': 'titre',
      'list.titles': 'titres',

      // Import/Export
      'import.title': 'Importer depuis TV Time',
      'import.selectFile': 'Sélectionner fichier',
      'import.pickFile': 'Choisir le fichier zip',
      'import.change': 'Changer',
      'import.importing': 'Importation en cours',
      'import.importSeries': 'Importer',
      'import.done': 'Terminé',
      'import.seriesName': 'Nom de la série',
      'import.imported': 'série(s) importée(s).',
      'import.failed': 'échec(s) (réessaie plus tard).',

      // Time units
      'time.days': 'JOURS',
      'time.hours': 'HEURES',
      'time.months': 'MOIS',
      'time.day': 'JOUR',
      'time.shortMonths': 'mois',
      'time.shortDays': 'j',
      'time.shortHours': 'h',

      // Days
      'day.yesterday': 'HIER',
      'day.today': 'AUJOURD\'HUI',
      'day.tomorrow': 'DEMAIN',
      'day.unknown': 'DATE INCONNUE',

      // Time spans
      'timespan.thisWeek': 'Cette semaine',
      'timespan.nextWeek': 'La semaine prochaine',
      'timespan.nextWeeks': 'Les semaines prochaines',

      // Counts
      'count.episode': 'épisode',
      'count.episodes': 'épisodes',

      // Weekdays
      'weekday.monday': 'LUNDI',
      'weekday.tuesday': 'MARDI',
      'weekday.wednesday': 'MERCREDI',
      'weekday.thursday': 'JEUDI',
      'weekday.friday': 'VENDREDI',
      'weekday.saturday': 'SAMEDI',
      'weekday.sunday': 'DIMANCHE',

      // Months (abbreviated)
      'month.january': 'JANV.',
      'month.february': 'FÉVR.',
      'month.march': 'MARS',
      'month.april': 'AVR.',
      'month.may': 'MAI',
      'month.june': 'JUIN',
      'month.july': 'JUIL.',
      'month.august': 'AOÛT',
      'month.september': 'SEPT.',
      'month.october': 'OCT.',
      'month.november': 'NOV.',
      'month.december': 'DÉC.',

      // Badges
      'badge.new': 'NOUVEAU',
      'badge.premiere': 'PREMIERE',
      'badge.aired': 'DIFFUSÉ',
      'badge.mostRecent': 'PLUS RÉCENT',
      'badge.rewatched': 'REVU',

      // Detail screens
      'detail.about': 'À propos',
      'detail.episodes': 'Épisodes',
      'detail.cast': 'Casting',
      'detail.similar': 'Similaire',
      'detail.couldNotLoad': 'Impossible de charger.',

      // Dialogs
      'dialog.editProfile': 'Modifier le profil',
      'dialog.editProfileName': 'Modifier le nom du profil',

      // Empty states
      'empty.noResults': 'Aucun résultat.',
      'empty.tryAgain': 'Réessayer',
      'empty.loadFailed': 'Impossible de charger.',
    },
    'en': {
      // Navigation
      'nav.profile': 'Profile',
      'view.showGrid': 'Show as grid',
      'view.showList': 'Show as list',
      'nav.series': 'Series',
      'nav.films': 'Films',
      'nav.explore': 'Explore',

      // Common
      'common.ok': 'OK',
      'common.cancel': 'Cancel',
      'common.save': 'Save',
      'common.delete': 'Delete',
      'common.reset': 'Reset',
      'common.apply': 'Apply',
      'common.filters': 'FILTERS',
      'common.sortBy': 'Sort by',
      'common.edit': 'Edit',
      'common.change': 'Change',
      'common.done': 'Done',
      'common.retry': 'Retry',
      'common.loadMore': 'Load more',
      'common.chooseFile': 'Choose zip file',
      'common.yes': 'Yes',
      'common.no': 'No',

      // Sort options
      'sort.lastActivity': 'Last watched',
      'sort.lastAdded': 'Last added',
      'sort.alphabetical': 'Alphabetical',

      // Filter options
      'filter.all': 'All',
      'filter.watching': 'Watching',
      'filter.completed': 'Watched',
      'filter.notStarted': 'Not started',
      'filter.progress': 'Progress',
      'filter.favorites': 'Favorites',
      'filter.seriesAll': 'All',
      'filter.seriesInProgress': 'Your shows in progress',
      'filter.seriesNotStarted': "Haven't started",
      'filter.seriesUpToDate': 'Up to date',
      'filter.seriesCompleted': 'Completed',
      'filter.seriesCancelled': 'Cancelled',
      'filter.filmsAll': 'All',
      'filter.filmsWatched': 'Watched',
      'filter.filmsUnwatched': 'Not watched',

      // Group labels
      'group.inProgress': 'WATCHING',
      'group.notStarted': 'NOT STARTED',
      'group.upToDate': 'UP TO DATE',
      'group.completed': 'COMPLETED',
      'group.cancelled': 'CANCELLED',
      'group.watched': 'WATCHED',
      'group.notWatched': 'NOT WATCHED',

      // Series
      'series.toWatch': 'WATCHING',
      'series.upcoming': 'UPCOMING',
      'series.watchHistory': 'WATCH HISTORY',
      'series.showHistory': 'Show history',
      'series.notWatching': 'HAVEN\'T WATCHED IN A WHILE',
      'series.notStarted': 'NOT STARTED',
      'series.statusOngoing': 'Ongoing',
      'series.statusEnded': 'Ended',
      'series.statusCancelled': 'Cancelled',
      'celebrate.seriesCompleted': 'Series completed!',
      'series.allCaughtUp': 'All caught up.',
      'series.trackShow': 'Track a show from Explorer to see it here.',
      'series.upcomingEmpty': 'No upcoming episodes scheduled.',

      // Rewatch
      'rewatch.section': 'REWATCHING',
      'rewatch.nth': 'Viewing no. {n}',
      'rewatch.label': 'Rewatch',
      'rewatch.newEpisode': 'NEW EPISODE',
      'rewatch.start': 'Rewatch the series',
      'rewatch.startFrom': 'Rewatch the series from…',
      'rewatch.fromStart': 'The beginning',
      'rewatch.resume': 'Where you left off',
      'rewatch.resumeCount': '{n} episode already marked as rewatched',
      'rewatch.resumeCounts': '{n} episodes already marked as rewatched',
      'rewatch.progress': '{done} of {total} episodes rewatched',
      'rewatch.suggest': 'Rewatching this series?',
      'rewatch.follow': 'TRACK IT',
      'rewatch.stop': 'Stop',
      'rewatch.stopTitle': 'Stop this rewatch?',
      'rewatch.stopBody': 'Episodes already rewatched stay counted. Your normal progress does not change.',
      'rewatch.keepGoing': 'Keep going',
      'rewatch.previousTitle': 'Mark previous episodes?',
      'rewatch.previousBody': 'Also mark the previous episodes of this season as rewatched?',
      'rewatch.uncheckSeasonTitle': 'Uncheck the season?',
      'rewatch.uncheckSeasonBody': 'Its episodes will go back to your rewatch list.',
      'rewatch.uncheck': 'Uncheck',
      'rewatch.checkAllTitle': 'Mark everything as rewatched?',
      'rewatch.checkAllBody': '{n} episodes left. This will finish the rewatch.',
      'rewatch.checkAll': 'Mark all',
      'rewatch.finished': 'Rewatch complete!',
      'rewatch.timesWatched': 'Watched {n} times',
      'rewatch.saveFailed': 'Could not save. Try again.',
      'rewatch.includedTime': 'Including {time} of rewatching',
      'profile.seriesRewatched': 'Rewatched series',

      // Films
      'films.toWatch': 'TO WATCH',
      'films.nothingToWatch': 'No titles match this filter.',
      'films.trackMovie': 'Track a movie from Explorer to see it here.',

      // Profile
      'profile.stats': 'Screen time',
      'profile.lists': 'My lists',
      'profile.createList': 'CREATE A LIST',
      'profile.friends': 'Friends',
      'profile.import': 'Import from TV Time',
      'profile.signOut': 'Sign out',
      'profile.user': 'User',
      'profile.seriesWatched': 'series watched',
      'profile.filmsWatched': 'films watched',
      'profile.episodesWatched': 'episodes watched',
      'profile.timeSpentSeries': 'Series',
      'profile.timeSpentFilms': 'Films',
      'profile.editProfile': 'EDIT',
      'profile.series': 'Series',
      'profile.seriesFavorite': 'Favorite series',
      'profile.films': 'Films',
      'profile.filmsFavorite': 'Favorite films',

      // Friends
      'friends.title': 'Friends',
      'friends.addFriend': 'Friend email to add',
      'friends.addButton': 'Link',
      'friends.removeButton': 'Remove',
      'friends.placeholder': 'Add a friend by email...',
      'friends.viewProfile': 'VIEW',

      // Media detail
      'media.markAs': 'Mark as...',
      'media.notWatched': 'Not watched',
      'media.watchedOnce': 'Watched once',
      'media.watchedNotWatched': 'Watched/Not watched',
      'media.watching': 'WATCHING',
      'media.addToLibrary': 'ADD TO LIBRARY',
      'media.addToList': 'Add to list',
      'media.removeFromLibrary': 'Remove from library',
      'media.couldNotLoad': 'Could not load this movie.',

      // Login
      'login.tagline': 'Track what you watch',
      'login.signInWithGoogle': 'Sign in with Google',
      'login.failed': 'Sign-in failed. Try again.',

      // Settings
      'settings.title': 'Settings',
      'settings.appearance': 'Appearance',
      'settings.general': 'General',
      'settings.data': 'Data',
      'settings.account': 'Account',
      'settings.theme': 'Theme',
      'settings.themeLight': 'Light',
      'settings.themeDark': 'Dark',
      'settings.themeAuto': 'Auto',
      'settings.language': 'Language',
      'settings.languageFrench': 'French',
      'settings.languageEnglish': 'English',
      'settings.notifications': 'Notifications',
      'settings.notificationsDesc': 'Notifications for new episodes',
      'settings.exportLibrary': 'Export my library',
      'settings.exportLibraryDesc': 'Generates a CSV file of your shows and movies',
      'settings.exportInProgress': 'Generating file…',
      'settings.exportSuccess': 'Library exported',
      'settings.exportError': 'Export failed. Try again.',
      'settings.exportEmpty': 'Your library is empty.',
      'settings.clearCache': 'Clear cache',
      'settings.clearCacheDesc': 'Removes cached TMDB data',
      'settings.logout': 'Sign out',
      'settings.logoutConfirm': 'Sign out?',
      'settings.logoutDesc': 'You will be signed out of your account.',
      'settings.clearCacheConfirm': 'Clear cache?',
      'settings.clearCacheConfirmDesc':
          'This will remove cached TMDB data. You can reload it later.',
      'settings.cacheClear': 'Cache cleared',

      // Surprise-moi
      'surprise.cardTitle': 'Surprise me tonight',
      'surprise.cardSubtitle': "We'll pick for you",
      'surprise.title': 'Tonight, you\'re watching...',
      'surprise.watch': "Let's go",
      'surprise.reroll': 'Another suggestion',
      'surprise.empty': "Nothing left to suggest, you've watched it all!",
      'surprise.notFound': 'Could not load the suggestion.',

      // Friend comparison
      'compare.cardTitle': 'Compare our libraries',
      'compare.title': 'Comparison',
      'compare.you': 'You',
      'compare.episodes': 'Episodes watched',
      'compare.movies': 'Movies watched',
      'compare.commonTitles': 'IN COMMON',
      'compare.noCommon': 'No shared shows or movies yet.',
      'compare.error': 'Could not load the comparison.',

      // Year recap
      'recap.cardTitle': '{year} Recap',
      'recap.cardSubtitle': 'Your year at a glance',
      'recap.introTitle': 'Your {year} on Showtime',
      'recap.episodesWatched': 'episodes watched',
      'recap.moviesWatched': 'movies watched',
      'recap.watchTimeHours': 'hours spent watching',
      'recap.watchTimeDays': 'days spent watching',
      'recap.topShow': 'Your show of the year',
      'recap.showsCompleted': 'shows completed',
      'recap.itemsAdded': 'added to your library',
      'recap.outro': 'See you next year!',
      'recap.error': 'Could not generate the recap.',
      'recap.empty': 'Not enough activity this year for a recap.',

      // Export CSV
      'export.type': 'Type',
      'export.title': 'Title',
      'export.status': 'Status',
      'export.addedAt': 'Added on',
      'export.favorite': 'Favorite',
      'export.completed': 'Completed',
      'export.episodesWatched': 'Episodes watched',
      'export.episodesTotal': 'Total episodes',
      'export.rewatches': 'Rewatches',
      'export.tv': 'Show',
      'export.movie': 'Movie',
      'export.statusWatching': 'Watching',
      'export.statusCompleted': 'Completed',
      'export.statusPlanToWatch': 'Plan to watch',

      // Explorer
      'explorer.trending': 'Trending',
      'explorer.popular': 'Popular',
      'explorer.topRated': 'Top Rated',
      'explorer.search': 'Search for a movie or series...',
      'explorer.noResults': 'No results.',
      'explorer.browseAllSeries': 'BROWSE ALL SERIES',
      'explorer.browseAllMovies': 'BROWSE ALL MOVIES',
      'explorer.allSeries': 'All series',
      'explorer.allMovies': 'All movies',
      'explorer.bestSeriesForYou': 'Best series for you',
      'explorer.seriesTrending': 'Series trending',
      'explorer.popularInYourCountry': 'Popular in your country',
      'explorer.moviesTrending': 'Movies trending',
      'explorer.popularMovies': 'Popular movies',
      'explorer.series': 'Series',
      'explorer.movie': 'Movie',
      'explorer.searchFailed':
          'Search failed. Check your connection and try again.',

      // List operations
      'list.rename': 'Rename list',
      'list.createNew': 'New list',
      'list.delete': 'Delete list?',
      'list.deleteConfirm': 'will be permanently deleted.',
      'list.empty': 'This list is empty.',
      'list.items': 'item(s)',
      'list.title': 'title',
      'list.titles': 'titles',

      // Import/Export
      'import.title': 'Import from TV Time',
      'import.selectFile': 'Select file',
      'import.pickFile': 'Choose zip file',
      'import.change': 'Change',
      'import.importing': 'Importing',
      'import.importSeries': 'Import',
      'import.done': 'Done',
      'import.seriesName': 'Series name',
      'import.imported': 'series imported.',
      'import.failed': 'failure(s) (will retry later).',

      // Time units
      'time.days': 'DAYS',
      'time.hours': 'HOURS',
      'time.months': 'MONTHS',
      'time.day': 'DAY',
      'time.shortMonths': 'mo',
      'time.shortDays': 'd',
      'time.shortHours': 'h',

      // Days
      'day.yesterday': 'YESTERDAY',
      'day.today': 'TODAY',
      'day.tomorrow': 'TOMORROW',
      'day.unknown': 'UNKNOWN DATE',

      // Time spans
      'timespan.thisWeek': 'This week',
      'timespan.nextWeek': 'Next week',
      'timespan.nextWeeks': 'Next weeks',

      // Counts
      'count.episode': 'episode',
      'count.episodes': 'episodes',

      // Weekdays
      'weekday.monday': 'MONDAY',
      'weekday.tuesday': 'TUESDAY',
      'weekday.wednesday': 'WEDNESDAY',
      'weekday.thursday': 'THURSDAY',
      'weekday.friday': 'FRIDAY',
      'weekday.saturday': 'SATURDAY',
      'weekday.sunday': 'SUNDAY',

      // Months (abbreviated)
      'month.january': 'JAN.',
      'month.february': 'FEB.',
      'month.march': 'MAR.',
      'month.april': 'APR.',
      'month.may': 'MAY',
      'month.june': 'JUN.',
      'month.july': 'JUL.',
      'month.august': 'AUG.',
      'month.september': 'SEP.',
      'month.october': 'OCT.',
      'month.november': 'NOV.',
      'month.december': 'DEC.',

      // Badges
      'badge.new': 'NEW',
      'badge.premiere': 'PREMIERE',
      'badge.aired': 'AIRED',
      'badge.mostRecent': 'MOST RECENT',
      'badge.rewatched': 'REWATCHED',

      // Detail screens
      'detail.about': 'About',
      'detail.episodes': 'Episodes',
      'detail.cast': 'Cast',
      'detail.similar': 'Similar',
      'detail.couldNotLoad': 'Could not load.',

      // Dialogs
      'dialog.editProfile': 'Edit profile',
      'dialog.editProfileName': 'Edit profile name',

      // Empty states
      'empty.noResults': 'No results.',
      'empty.tryAgain': 'Try again',
      'empty.loadFailed': 'Could not load.',
    },
  };

  static String get(String key, {String language = 'fr'}) {
    return _translations[language]?[key] ?? key;
  }

  static String getOrDefault(
    String key,
    String defaultValue, {
    String language = 'fr',
  }) {
    return _translations[language]?[key] ?? defaultValue;
  }
}

extension StringLocalization on String {
  String tr({String language = 'fr'}) =>
      AppStrings.get(this, language: language);
}
