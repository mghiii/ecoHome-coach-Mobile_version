import 'package:flutter/widgets.dart';

class AppStrings {
  AppStrings(this.locale);

  final Locale locale;

  static AppStrings of(BuildContext context) {
    final locale = Localizations.localeOf(context);
    return AppStrings(locale);
  }

  String t(String key) {
    final lang = locale.languageCode;
    return (_values[lang]?[key]) ?? (_values['en']?[key]) ?? key;
  }

  static const Map<String, Map<String, String>> _values = {
    'fr': {
      'app.title': 'EcoHome Coach',
      'nav.dashboard': 'Dashboard',
      'nav.actions': 'Actions',
      'nav.chat': 'Chat IA',
      'nav.settings': 'Paramètres',
      'auth.signIn': 'Connexion',
      'auth.signUp': 'Créer un compte',
      'auth.email': 'Email',
      'auth.password': 'Mot de passe',
      'auth.forgot': 'Mot de passe oublié ?',
      'auth.reset': 'Réinitialiser',
      'auth.logout': 'Déconnexion',
      'common.save': 'Enregistrer',
      'common.continue': 'Continuer',
      'common.cancel': 'Annuler',
      'common.loading': 'Chargement…',
      'settings.language': 'Langue',
      'settings.theme': 'Thème',
      'settings.theme.system': 'Système',
      'settings.theme.light': 'Clair',
      'settings.theme.dark': 'Sombre',
      'settings.admin': 'Admin',
      'dashboard.quickActions': 'Accès rapide',
      'dashboard.newAudit': 'Nouvelle étiquette',
      'dashboard.consumption': 'Consommation',
      'dashboard.colocation': 'Colocation',
      'dashboard.notifications': 'Alertes IA',
      'actions.title': 'Actions éco',
      'chat.title': 'Assistant IA',
      'onboarding.title': 'Onboarding',
      'onboarding.subtitle':
          'Quelques questions pour personnaliser vos conseils',
      'admin.title': 'Tableau de bord admin',
      'admin.pdf': 'Rapport PDF',
      'bills.title': 'Factures',
      'bills.upload': 'Importer une facture',
    },
    'en': {
      'app.title': 'EcoHome Coach',
      'nav.dashboard': 'Dashboard',
      'nav.actions': 'Actions',
      'nav.chat': 'AI Chat',
      'nav.settings': 'Settings',
      'auth.signIn': 'Sign in',
      'auth.signUp': 'Create account',
      'auth.email': 'Email',
      'auth.password': 'Password',
      'auth.forgot': 'Forgot password?',
      'auth.reset': 'Reset',
      'auth.logout': 'Sign out',
      'common.save': 'Save',
      'common.continue': 'Continue',
      'common.cancel': 'Cancel',
      'common.loading': 'Loading…',
      'settings.language': 'Language',
      'settings.theme': 'Theme',
      'settings.theme.system': 'System',
      'settings.theme.light': 'Light',
      'settings.theme.dark': 'Dark',
      'settings.admin': 'Admin',
      'dashboard.quickActions': 'Quick actions',
      'dashboard.newAudit': 'New label',
      'dashboard.consumption': 'Consumption',
      'dashboard.colocation': 'Colocation',
      'dashboard.notifications': 'AI alerts',
      'actions.title': 'Eco actions',
      'chat.title': 'AI Assistant',
      'onboarding.title': 'Onboarding',
      'onboarding.subtitle': 'A few questions to personalize recommendations',
      'admin.title': 'Admin dashboard',
      'admin.pdf': 'PDF report',
      'bills.title': 'Bills',
      'bills.upload': 'Upload a bill',
    },
  };
}
