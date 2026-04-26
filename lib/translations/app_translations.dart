import 'package:get/get.dart';

class AppTranslations extends Translations {
  @override
  Map<String, Map<String, String>> get keys => {
    'en_US': {
      // ── Navigation ─────────────────────────────────────
      'search':             'Search',
      'tv':                 'TV',
      'favorites':          'Favorites',
      'recent':             'Recent',
      'all_channels':       'All Channels',
      'movies':             'Movies',
      'channels':           'channels',
      'categories':         'CATEGORIES',
      'guide':              'Guide',

      // ── Home ───────────────────────────────────────────
      'select_channel':        'Select a channel',
      'watch_now':             'Watch Now',
      'watch':                 'Watch',
      'no_channels':           'No channels',
      'loading_channels':      'Loading Channels...',
      'search_channels':       'Search channels...',
      'recently_watched':      'Recently Watched',
      'recent_searches':       'RECENT SEARCHES',
      'no_recent':             'No recently watched channels',
      'no_details':            'No Details',
      'live_broadcast':        'Live Broadcast',
      'on_air':                'On Air',
      'coming_up_next':        'Coming Up Next',
      'no_epg':                'No EPG data',
      'live':                  'LIVE',
      'live_on':               'Live • Streaming on',
      'live_channel':          'Live Channel',
      'streaming_live':        'Streaming Live',
      'no_schedule_available': 'No schedule available for this channel',
      'on_now':                'ON NOW',
      'ended':                 'Ended',
      'in':                    'In',
      'loading_tv_guide':      'Loading TV Guide',
      'search_select_channel': 'Search and select a channel',
      'start_typing_search':   'Start typing to search channels',
      'starting':              'Starting',



      // ── Login ───────────────────────────────────────────
      'sign_in':             'Sign In',
      'access_subscription': 'Access your IPTV subscription below',
      'username_label':      'USERNAME',
      'enter_username':      'Enter your username',
      'password_label':      'PASSWORD',
      'enter_password':      'Enter your password',
      'start_streaming':     'Start Streaming',

      // ── Error messages ──────────────────────────────────
      'err_empty_credentials':   'Please enter username and password',
      'err_invalid_credentials': 'Invalid username or password. Please try again.',
      'err_not_activated':       'Your subscription is not active yet. Please contact your service provider to get started.',
      'err_no_internet':         'Cannot connect to server. Please check your internet connection and try again.',
      'err_pin_match':           'PINs do not match or must be 4 digits',

      // ── Terms ────────────────────────────────────────────
      'terms_title':      'Terms & Conditions',
      'terms_decline':    'Decline',
      'terms_accept':     'Accept & Continue',
      'terms_p1':         'Streamz TV owns the legal rights to the application and has built the Streamz TV as a premium app.',
      'terms_p2':         'This page is used to inform visitors regarding our policies. If you choose to use our Service, then you agree to the collection and use of information in relation to this policy. The Personal Information that we collect is used for providing and improving the Service. We will not use or share your information with anyone except as described in this Privacy Policy.',
      'terms_p3':         'The terms used in this Privacy Policy have the same meanings as in our Terms and Conditions, which is accessible at Streamz TV unless otherwise defined in this Privacy Policy.',
      'terms_info_title': 'Information Collection and Use',
      'terms_info_body':  'For a better experience, while using our Service, we may require you to provide us with certain personally identifiable information. The information that we request will be retained by us and used as described in this privacy policy.',

      // ── Settings ────────────────────────────────────────
      'settings':           'Settings',
      'general':            'General',
      'appearance':         'Appearance',
      'playback':           'Playback',
      'parental_controls':  'Parental Controls',
      'language':           'Language',
      'about':              'About',
      'logout':             'Logout',
      'back':               'Back',

      // ── General settings ────────────────────────────────
      'turn_on_last_channel':          'Turn on last channel on start',
      'resume_last_channel':           'Resume last channel on start',
      'resume_last_channel_sub':       'Automatically plays the last watched channel',
      'Turn on last channel on start': 'Turn on last channel on start',

      // ── Appearance settings ─────────────────────────────
      'dark_theme':     'Dark Theme',
      'dark_theme_sub': 'Toggle dark or light mode',

      // ── Playback settings ───────────────────────────────
      'stream_quality':     'Stream Quality',
      'stream_quality_sub': 'Preferred video quality when available',
      'preferred_quality':  'Preferred Quality',
      'buffer_size':        'Buffer Size',
      'buffer_size_sub':    'Larger buffer reduces stuttering on slow connections',
      'changes_apply':      'Changes apply on next channel load.',
      'normal':             'Normal',
      'quality':            'Quality',
      'auto':               'Auto',
      'Auto':               'Auto',
      'Small':              'Small',
      'Medium':             'Medium',
      'Large':              'Large',

      // ── Parental controls ────────────────────────────────
      'enter_pin':          'Enter your PIN to access this content.',
      'pin_set':            'PIN is set',
      'set_pin':            'Set PIN',
      'set_a_pin':          'Set a PIN',
      'new_pin':            'New PIN',
      'confirm_pin':        'Confirm PIN',
      'enter_pin_hint':     'Enter PIN',
      'clear':              'Clear',
      'clear_pin':          'Clear PIN',
      'enable_parental':    'Enable Parental Controls',
      'enable_parental_sub':'Requires PIN to access adult content',
      'incorrect_pin':      'Incorrect PIN',
      'pin_min':            'PIN must be at least 4 digits',
      'pin_mismatch':       'PINs do not match',
      'unlock':             'Unlock',

      // ── Language ─────────────────────────────────────────
      'select_language':     'Select Language',
      'select_language_sub': 'Choose your preferred language',

      // ── About ─────────────────────────────────────────────
      'version':                'Version',
      'Version 1.0.0':          'Version 1.0.0',
      'premium_iptv':           'Premium IPTV Experience',
      'Premium IPTV Experience':'Premium IPTV Experience',

      // ── Exit ──────────────────────────────────────────────
      'exit_app':     'Exit App?',
      'exit_confirm': 'Are you sure you want to exit Streamz TV?',
      'cancel':       'Cancel',
      'exit':         'Exit',

      // ── Player ────────────────────────────────────────────
      'player_android_only': 'Video player works on Android only.',
      'err_subscription_expired': 'Your subscription has expired. Please contact your provider to renew.',


    },










    'es_MX': {
      // ── Navigation ─────────────────────────────────────
      'search':             'Buscar',
      'tv':                 'TV',
      'favorites':          'Favoritos',
      'recent':             'Recientes',
      'all_channels':       'Todos los canales',
      'movies':             'Películas',
      'channels':           'canales',
      'categories':         'CATEGORÍAS',
      'guide':              'Guía',

      // ── Home ───────────────────────────────────────────
      'select_channel':        'Selecciona un canal',
      'watch_now':             'Ver Ahora',
      'watch':                 'Ver',
      'no_channels':           'Sin canales',
      'loading_channels':      'Cargando Canales...',
      'search_channels':       'Buscar canales...',
      'recently_watched':      'Visto Recientemente',
      'recent_searches':       'BÚSQUEDAS RECIENTES',
      'no_recent':             'Sin canales vistos recientemente',
      'no_details':            'Sin Detalles',
      'live_broadcast':        'Transmisión en Vivo',
      'on_air':                'En Vivo',
      'coming_up_next':        'A Continuación',
      'no_epg':                'Sin datos EPG',
      'live':                  'EN VIVO',
      'live_on':               'En vivo • Transmitiendo en',
      'live_channel':          'Canal en Vivo',
      'streaming_live':        'Transmitiendo en Vivo',
      'no_schedule_available': 'Sin horario disponible para este canal',
      'on_now':                'AHORA',
      'ended':                 'Finalizado',
      'in':                    'En',
      'loading_tv_guide':      'Cargando Guía de TV',
      'search_select_channel': 'Busca y selecciona un canal',
      'start_typing_search':   'Empieza a escribir para buscar canales',
      'starting':              'Iniciando',



      // ── Login ───────────────────────────────────────────
      'sign_in':             'Iniciar Sesión',
      'access_subscription': 'Acceda a su suscripción IPTV abajo',
      'username_label':      'USUARIO',
      'enter_username':      'Ingrese su usuario',
      'password_label':      'CONTRASEÑA',
      'enter_password':      'Ingrese su contraseña',
      'start_streaming':     'Comenzar a ver',

      // ── Error messages ──────────────────────────────────
      'err_empty_credentials':   'Por favor ingrese usuario y contraseña',
      'err_invalid_credentials': 'Usuario o contraseña inválidos. Por favor intente de nuevo.',
      'err_not_activated':       'Tu suscripción aún no está activa. Por favor contacta a tu proveedor de servicio.',
      'err_no_internet':         'No se puede conectar al servidor. Por favor verifica tu conexión a internet e intenta de nuevo.',
      'err_pin_match':           'Los PIN no coinciden o deben tener 4 dígitos',

      // ── Terms ────────────────────────────────────────────
      'terms_title':      'Términos y Condiciones',
      'terms_decline':    'Rechazar',
      'terms_accept':     'Aceptar y Continuar',
      'terms_p1':         'Streamz TV posee los derechos legales de la aplicación y ha desarrollado Streamz TV como una aplicación premium.',
      'terms_p2':         'Esta página se utiliza para informar a los visitantes sobre nuestras políticas. Si elige usar nuestro Servicio, acepta la recopilación y el uso de información en relación con esta política. La información personal que recopilamos se utiliza para proporcionar y mejorar el Servicio. No usaremos ni compartiremos su información con nadie excepto como se describe en esta Política de Privacidad.',
      'terms_p3':         'Los términos utilizados en esta Política de Privacidad tienen los mismos significados que en nuestros Términos y Condiciones, accesibles en Streamz TV, a menos que se definan de otra manera en esta Política de Privacidad.',
      'terms_info_title': 'Recopilación y Uso de Información',
      'terms_info_body':  'Para una mejor experiencia al usar nuestro Servicio, es posible que le solicitemos que nos proporcione cierta información de identificación personal. La información que solicitamos será retenida por nosotros y utilizada según se describe en esta política de privacidad.',

      // ── Settings ────────────────────────────────────────
      'settings':           'Configuración',
      'general':            'General',
      'appearance':         'Apariencia',
      'playback':           'Reproducción',
      'parental_controls':  'Control Parental',
      'language':           'Idioma',
      'about':              'Acerca de',
      'logout':             'Cerrar Sesión',
      'back':               'Atrás',

      // ── General settings ────────────────────────────────
      'turn_on_last_channel':          'Encender el último canal al iniciar',
      'resume_last_channel':           'Reanudar último canal al iniciar',
      'resume_last_channel_sub':       'Reproduce automáticamente el último canal visto',
      'Turn on last channel on start': 'Encender el último canal al iniciar',

      // ── Appearance settings ─────────────────────────────
      'dark_theme':     'Tema Oscuro',
      'dark_theme_sub': 'Alternar entre modo oscuro y claro',

      // ── Playback settings ───────────────────────────────
      'stream_quality':     'Calidad de Transmisión',
      'stream_quality_sub': 'Calidad de video preferida cuando esté disponible',
      'preferred_quality':  'Calidad Preferida',
      'buffer_size':        'Tamaño de Buffer',
      'buffer_size_sub':    'Un buffer mayor reduce los cortes en conexiones lentas',
      'changes_apply':      'Los cambios se aplican en la próxima carga.',
      'normal':             'Normal',
      'quality':            'Calidad',
      'auto':               'Automático',
      'Auto':               'Automático',
      'Small':              'Pequeño',
      'Medium':             'Medio',
      'Large':              'Grande',

      // ── Parental controls ────────────────────────────────
      'enter_pin':          'Ingresa tu PIN para acceder a este contenido.',
      'pin_set':            'PIN establecido',
      'set_pin':            'Establecer PIN',
      'set_a_pin':          'Establecer un PIN',
      'new_pin':            'Nuevo PIN',
      'confirm_pin':        'Confirmar PIN',
      'enter_pin_hint':     'Ingresar PIN',
      'clear':              'Limpiar',
      'clear_pin':          'Borrar PIN',
      'enable_parental':    'Activar Control Parental',
      'enable_parental_sub':'Requiere PIN para acceder a contenido adulto',
      'incorrect_pin':      'PIN incorrecto',
      'pin_min':            'El PIN debe tener al menos 4 dígitos',
      'pin_mismatch':       'Los PINs no coinciden',
      'unlock':             'Desbloquear',

      // ── Language ─────────────────────────────────────────
      'select_language':     'Seleccionar Idioma',
      'select_language_sub': 'Elige tu idioma preferido',

      // ── About ─────────────────────────────────────────────
      'version':                'Versión',
      'Version 1.0.0':          'Versión 1.0.0',
      'premium_iptv':           'Experiencia IPTV Premium',
      'Premium IPTV Experience':'Experiencia IPTV Premium',

      // ── Exit ──────────────────────────────────────────────
      'exit_app':     '¿Salir de la App?',
      'exit_confirm': '¿Estás seguro de que quieres salir de Streamz TV?',
      'cancel':       'Cancelar',
      'exit':         'Salir',

      // ── Player ────────────────────────────────────────────
      'player_android_only': 'El reproductor de video solo funciona en Android.',
      'err_subscription_expired': 'Tu suscripción ha expirado. Contacta a tu proveedor para renovar.',

    },
  };
}