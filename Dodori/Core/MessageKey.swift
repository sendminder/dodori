enum MessageKey: String, CaseIterable {
    case appName, settings, language, systemLanguage, languageHint, playback
    case resumePosition, autoPlay, seekInterval, seconds, close
    case cancel, create, rename, delete, remove
    case add, library, allMusic, favorites, playlists
    case newPlaylist, search, clearSearch, searchResults, noResults
    case searchHint, emptyFavorites, favoritesHint, showAll, dropMusic
    case dropMusicHint, emptyPlaylist, playlistHint, addMusic, oneSong
    case manySongs, durationHM, durationMS, durationS, title
    case artist, album, unknownArtist, songMenu, managePlaylist
    case addToPlaylist, addFavorite, removeFavorite, moveTop, moveBottom
    case showInFinder, relinkFile, removeFromLibrary, removeFromPlaylist, renamePlaylist
    case deletePlaylist, playlistName, nameTaken, confirmDelete, deleteDetails
    case confirmRemove, removeDetails, play, pause, playList
    case previous, next, shuffle, repeatMenu, cycleRepeat
    case repeatOff, repeatAll, repeatOne, loop, markA
    case markB, clearLoop, showCurrent, noSong, position
    case volume, mute, unmute, shortcuts, keyboardShortcuts
    case addFileOrFolder, playSelection, removeSelection, playPause, previousNext
    case seekShortcut, adjustVolume, repeatShortcut, loopShortcut, waveformShortcut
    case shiftDrag, libraryBackup, saveDisabled, saveFailed, addedTo
    case alreadyAdded, chooseFiles, scanning, importing, stopImport
    case partialImport, noFiles, imported, dropFailed, locateFile
    case relink, unreadableFile, linkedElsewhere, relinked, deviceChanged
    case noDevice, cantPlay, audioFailed, invalidA, pointA
    case invalidB
    case equalizer, eqTitle, eqEnable, eqPreamp, eqPreset
    case eqCustom, eqFlat, eqBass, eqTreble, eqVoice
    case eqRock, eqAcoustic, eqNight, eqReset, eqHint
    case eqSave, eqName, eqNameTaken, eqDelete, eqDeleteDetail
    case eqSaved, save
}
