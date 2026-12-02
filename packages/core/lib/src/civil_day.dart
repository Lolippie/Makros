/// Clé de jour civil : année, mois et jour, en UTC à minuit.
///
/// Les valeurs doivent déjà être exprimées dans le calendrier et le fuseau
/// de l'utilisateur ; cette fonction ne convertit pas les instants UTC.
/// Seul helper de jour civil du projet (models, domaine, data).
DateTime civilDay(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);
