import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:async';

// Gemini AI Service
class GeminiService {
  static const String _apiKey = 'AIzaSyD9EWm_HX7eL7OQpVkcfP2PQFn0cRc_FIk';
  static const String _baseUrl = 'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash-exp:generateContent';

  static Future<List<Map<String, String>>> analyzeInput(String input) async {
    try {
      final prompt = '''
Analyze the following input and suggest 3-6 quick actions that a user might want to perform with this data. Return ONLY a JSON array of objects with "action" and "icon" fields. Be concise and practical.

Available actions and their exact icon names:
- "Save as Note" (icon: "note_add") - Always include this as first option
- "Copy to Clipboard" (icon: "copy")
- "Search Web" (icon: "search") 
- "Send Email" (icon: "email") - for email addresses
- "Call Number" (icon: "call") - for phone numbers
- "Send SMS" (icon: "message") - for phone numbers
- "Add to Contacts" (icon: "person_add") - for emails/phones
- "Open in Maps" (icon: "map") - for addresses
- "Translate Text" (icon: "translate") - for foreign text
- "Share Content" (icon: "share")
- "Create Calendar Event" (icon: "calendar") - for dates/times
- "Open Link" (icon: "link") - for URLs
- "Edit Note" (icon: "edit") - for note content
- "Set Reminder" (icon: "alarm") - for tasks/reminders

Input: "$input"

Return format example:
[
  {"action": "Save as Note", "icon": "note_add"},
  {"action": "Copy to Clipboard", "icon": "copy"},
  {"action": "Search Web", "icon": "search"}
]

Only return the JSON array, no other text.
''';

      final response = await http.post(
        Uri.parse('$_baseUrl?key=$_apiKey'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ],
          'generationConfig': {
            'temperature': 0.7,
            'topK': 40,
            'topP': 0.95,
            'maxOutputTokens': 1024,
          }
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final generatedText = data['candidates'][0]['content']['parts'][0]['text'] as String;
        
        // Extract JSON from the response
        final jsonStart = generatedText.indexOf('[');
        final jsonEnd = generatedText.lastIndexOf(']') + 1;
        
        if (jsonStart != -1 && jsonEnd > jsonStart) {
          final jsonString = generatedText.substring(jsonStart, jsonEnd);
          final List<dynamic> actions = json.decode(jsonString);
          
          return actions.map((action) => {
            'action': action['action'] as String,
            'icon': action['icon'] as String,
          }).toList();
        }
      }
    } catch (e) {
      print('Error calling Gemini API: $e');
    }
    
    // Fallback actions
    return [
      {'action': 'Save as Note', 'icon': 'note_add'},
      {'action': 'Copy to Clipboard', 'icon': 'copy'},
      {'action': 'Search Web', 'icon': 'search'},
    ];
  }

  static Future<String> generateNoteContent(String input, String instruction) async {
    try {
      final prompt = '''
Based on the following input and instruction, create a well-formatted note content. 
Make it clean, organized, and useful. Use markdown-like formatting where appropriate.

Input: "$input"
Instruction: "$instruction"

Return only the formatted note content, no other text.
''';

      final response = await http.post(
        Uri.parse('$_baseUrl?key=$_apiKey'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ],
          'generationConfig': {
            'temperature': 0.5,
            'topK': 40,
            'topP': 0.95,
            'maxOutputTokens': 1024,
          }
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['candidates'][0]['content']['parts'][0]['text'] as String;
      }
    } catch (e) {
      print('Error generating note content: $e');
    }
    
    return input; // Fallback to original input
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AIOLLMApp());
}

class AIOLLMApp extends StatefulWidget {
  const AIOLLMApp({super.key});

  @override
  State<AIOLLMApp> createState() => _AIOLLMAppState();
}

class _AIOLLMAppState extends State<AIOLLMApp> {
  ThemeMode _themeMode = ThemeMode.system;
  StreamSubscription? _intentTextStreamSubscription;
  String? _sharedText;

  @override
  void initState() {
    super.initState();
    _loadThemeMode();
    _initReceiveSharingIntent();
  }

  @override
  void dispose() {
    _intentTextStreamSubscription?.cancel();
    super.dispose();
  }

  void _initReceiveSharingIntent() {
    // Listen for shared content when app is closed and opened via share
    ReceiveSharingIntent.instance.getInitialMedia().then((List<SharedMediaFile> value) {
      if (value.isNotEmpty) {
        _handleSharedContent(value);
      }
    });

    // Listen for shared content when app is already opened
    _intentTextStreamSubscription = ReceiveSharingIntent.instance.getMediaStream().listen(
      (List<SharedMediaFile> value) {
        if (value.isNotEmpty) {
          _handleSharedContent(value);
        }
      },
      onError: (err) {
        print("Error receiving shared content: $err");
      }
    );
  }

  void _handleSharedContent(List<SharedMediaFile> sharedFiles) {
    String sharedText = '';
    
    for (final file in sharedFiles) {
      // For text sharing, the content will be in the path field
      if (file.path.isNotEmpty) {
        // Check if it's a URL, file path, or plain text
        if (file.path.startsWith('http://') || file.path.startsWith('https://')) {
          sharedText += file.path;
        } else if (file.path.contains('.') && !file.path.contains(' ')) {
          // Likely a file path - for now we'll skip files and focus on text
          continue;
        } else {
          // Plain text content
          sharedText += file.path;
        }
        sharedText += '\n';
      }
    }
    
    if (sharedText.isNotEmpty) {
      // Use SchedulerBinding to defer setState until after build is complete
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _sharedText = sharedText.trim();
          });
          
          // Tell the library that we are done processing the intent
          ReceiveSharingIntent.instance.reset();
        }
      });
    }
  }

  void _loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt('theme_mode') ?? 0;
    setState(() {
      _themeMode = ThemeMode.values[themeIndex];
    });
  }

  void _updateThemeMode(ThemeMode themeMode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('theme_mode', themeMode.index);
    setState(() {
      _themeMode = themeMode;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AIO LLM',
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.light,
        ),
        appBarTheme: const AppBarTheme(
          centerTitle: true,
          elevation: 0,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.dark,
        ),
        appBarTheme: const AppBarTheme(
          centerTitle: true,
          elevation: 0,
        ),
      ),
      home: HomeScreen(
        onThemeChanged: _updateThemeMode,
        sharedText: _sharedText,
        onSharedTextProcessed: () {
          setState(() {
            _sharedText = null;
          });
        },
      ),
    );
  }
}

class Note {
  final String id;
  final String content;
  final DateTime createdAt;
  final String dataType;

  Note({
    required this.id,
    required this.content,
    required this.createdAt,
    required this.dataType,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'content': content,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'dataType': dataType,
      };

  factory Note.fromJson(Map<String, dynamic> json) => Note(
        id: json['id'],
        content: json['content'],
        createdAt: DateTime.fromMillisecondsSinceEpoch(json['createdAt']),
        dataType: json['dataType'],
      );
}

class ChatMessage {
  final String id;
  final String content;
  final DateTime timestamp;
  final bool isUser;
  final List<QuickAction>? actions;

  ChatMessage({
    required this.id,
    required this.content,
    required this.timestamp,
    required this.isUser,
    this.actions,
  });
}

class HomeScreen extends StatefulWidget {
  final Function(ThemeMode) onThemeChanged;
  final String? sharedText;
  final VoidCallback? onSharedTextProcessed;

  const HomeScreen({
    super.key, 
    required this.onThemeChanged,
    this.sharedText,
    this.onSharedTextProcessed,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _chatScrollController = ScrollController();
  bool _isProcessing = false;
  List<QuickAction> _quickActions = [];
  String _detectedDataType = '';
  List<Note> _notes = [];

  @override
  void initState() {
    super.initState();
    _loadNotes();
    
    // Handle shared text if provided
    if (widget.sharedText != null && widget.sharedText!.isNotEmpty) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _handleSharedText(widget.sharedText!);
        }
      });
    }
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    
    // Handle new shared text
    if (widget.sharedText != null && 
        widget.sharedText != oldWidget.sharedText && 
        widget.sharedText!.isNotEmpty) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _handleSharedText(widget.sharedText!);
        }
      });
    }
  }

  void _handleSharedText(String sharedText) {
    // Use SchedulerBinding to defer operations until after build is complete
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        // Set the shared text in the input field
        _inputController.text = sharedText;
        
        // Focus the input field
        _inputFocusNode.requestFocus();
        
        // Automatically process the shared text
        _processInput();
        
        // Notify that shared text has been processed
        widget.onSharedTextProcessed?.call();
      }
    });
  }

  @override
  void dispose() {
    _inputController.dispose();
    _inputFocusNode.dispose();
    _chatScrollController.dispose();
    super.dispose();
  }

  void _loadNotes() async {
    final prefs = await SharedPreferences.getInstance();
    final notesJson = prefs.getStringList('notes') ?? [];
    setState(() {
      _notes = notesJson
          .map((noteStr) => Note.fromJson(json.decode(noteStr)))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    });
  }

  void _saveNote(String content, String dataType) async {
    final note = Note(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      content: content,
      createdAt: DateTime.now(),
      dataType: dataType,
    );

    setState(() {
      _notes.insert(0, note);
    });

    final prefs = await SharedPreferences.getInstance();
    final notesJson = _notes.map((note) => json.encode(note.toJson())).toList();
    await prefs.setStringList('notes', notesJson);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.white, size: 20),
              SizedBox(width: 8),
              Text('Note saved successfully'),
            ],
          ),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
  }

  void _processInput() async {
    if (_inputController.text.trim().isEmpty) return;

    setState(() {
      _isProcessing = true;
      _quickActions = [];
      _detectedDataType = '';
    });

    // Call AI analysis
    _analyzeAndGenerateActions(_inputController.text.trim());
  }

  void _analyzeAndGenerateActions(String input) async {
    try {
      // Get AI suggestions from Gemini
      final aiSuggestions = await GeminiService.analyzeInput(input);
      
      // Detect data type
      String dataType = _detectDataType(input);
      
      List<QuickAction> actions = [];
      
      // Always add "Save as Note" as the first action
      actions.add(QuickAction(
        icon: Icons.note_add,
        label: 'Save as Note',
        onTap: () => _saveNote(input, dataType),
        isPrimary: true,
      ));
      
      // Add AI-suggested actions
      for (final suggestion in aiSuggestions) {
        if (suggestion['action'] != 'Save as Note') {
          actions.add(QuickAction(
            icon: _getIconData(suggestion['icon'] ?? 'help'),
            label: suggestion['action'] ?? 'Unknown Action',
            onTap: () => _executeAIAction(suggestion['action'] ?? 'Unknown Action', input),
          ));
        }
      }
      
      setState(() {
        _isProcessing = false;
        _quickActions = actions;
        _detectedDataType = dataType;
      });
    } catch (e) {
      // Fallback to local analysis if AI fails
      _fallbackAnalysis(input);
    }
  }

  String _detectDataType(String input) {
    if (_isEmail(input)) {
      return '📧 Email Address';
    } else if (_isPhoneNumber(input)) {
      return '📞 Phone Number';
    } else if (_isAddress(input)) {
      return '📍 Address';
    } else {
      return '📝 Text';
    }
  }

  IconData _getIconData(String iconName) {
    switch (iconName.toLowerCase()) {
      case 'note_add':
        return Icons.note_add;
      case 'copy':
        return Icons.copy;
      case 'search':
        return Icons.search;
      case 'email':
        return Icons.email;
      case 'call':
        return Icons.call;
      case 'message':
        return Icons.message;
      case 'person_add':
        return Icons.person_add;
      case 'map':
        return Icons.map;
      case 'translate':
        return Icons.translate;
      case 'share':
        return Icons.share;
      case 'edit':
        return Icons.edit;
      case 'calendar':
        return Icons.calendar_today;
      case 'link':
        return Icons.link;
      case 'alarm':
        return Icons.alarm;
      default:
        return Icons.help_outline;
    }
  }

  void _executeAIAction(String action, String input) async {
    switch (action.toLowerCase()) {
      case 'copy to clipboard':
      case 'copy text':
      case 'copy':
        _copyToClipboard(input);
        break;
      case 'search web':
      case 'search':
        await _searchWeb(input);
        break;
      case 'send email':
        await _sendEmail(input);
        break;
      case 'call number':
        await _callNumber(input);
        break;
      case 'send sms':
      case 'send message':
        await _sendSMS(input);
        break;
      case 'add to contacts':
        await _addToContacts(input);
        break;
      case 'open in maps':
        await _openInMaps(input);
        break;
      case 'translate':
      case 'translate text':
        await _translateText(input);
        break;
      case 'share':
      case 'share content':
        await _shareContent(input);
        break;
      case 'open link':
        await _openLink(input);
        break;
      case 'create calendar event':
        await _createCalendarEvent(input);
        break;
      case 'set reminder':
        await _setReminder(input);
        break;
      default:
        _executeAction('Executing: $action');
        break;
    }
  }

  Future<void> _searchWeb(String query) async {
    final uri = Uri.parse('https://www.google.com/search?q=${Uri.encodeComponent(query)}');
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        // Fallback: try to open in browser using a generic https URL
        final browserUri = Uri.parse('https://www.google.com/search?q=${Uri.encodeComponent(query)}');
        final browserLaunched = await launchUrl(browserUri, mode: LaunchMode.externalApplication);
        if (!browserLaunched) {
          _executeAction('No browser found. Please install a web browser.');
        }
      }
    } catch (e) {
      _executeAction('Error opening web search: $e');
    }
  }

  Future<void> _sendEmail(String email) async {
    try {
      final uri = Uri.parse('mailto:$email');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        _executeAction('Cannot open email app');
      }
    } catch (e) {
      _executeAction('Error opening email: $e');
    }
  }

  Future<void> _callNumber(String phone) async {
    try {
      final uri = Uri.parse('tel:$phone');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        _executeAction('Cannot make phone call');
      }
    } catch (e) {
      _executeAction('Error making call: $e');
    }
  }

  Future<void> _sendSMS(String phone) async {
    try {
      final uri = Uri.parse('sms:$phone');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        _executeAction('Cannot open SMS app');
      }
    } catch (e) {
      _executeAction('Error opening SMS: $e');
    }
  }

  Future<void> _addToContacts(String contact) async {
    // This would require platform-specific implementation
    _executeAction('Adding to contacts: $contact');
  }

  Future<void> _openInMaps(String address) async {
    final encodedAddress = Uri.encodeComponent(address);
    Uri uri;
    if (Platform.isIOS) {
      uri = Uri.parse('http://maps.apple.com/?q=$encodedAddress');
    } else {
      uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$encodedAddress');
    }
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        // Fallback: try to open in browser
        final browserUri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$encodedAddress');
        final browserLaunched = await launchUrl(browserUri, mode: LaunchMode.externalApplication);
        if (!browserLaunched) {
          _executeAction('No maps or browser app found. Please install a maps or browser app.');
        }
      }
    } catch (e) {
      _executeAction('Error opening maps: $e');
    }
  }



  Future<void> _translateText(String text) async {
    try {
      final uri = Uri.parse('https://translate.google.com/?text=${Uri.encodeComponent(text)}');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        _executeAction('Cannot open translator');
      }
    } catch (e) {
      _executeAction('Error opening translator: $e');
    }
  }

  Future<void> _shareContent(String content) async {
    try {
      await Share.share(content);
    } catch (e) {
      _executeAction('Error sharing content: $e');
    }
  }

  Future<void> _openLink(String url) async {
    try {
      String processedUrl = url.trim();
      
      // Check if it's already a valid URL
      if (!processedUrl.startsWith('http://') && !processedUrl.startsWith('https://')) {
        // Add https:// if missing
        processedUrl = 'https://$processedUrl';
      }
      
      final uri = Uri.parse(processedUrl);
      
      // Validate the URL
      if (uri.host.isEmpty) {
        _executeAction('Invalid URL format');
        return;
      }
      
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        _executeAction('Cannot open link - no browser available');
      }
    } catch (e) {
      print('Error opening link: $e');
      _executeAction('Error opening link: ${e.toString()}');
    }
  }

  Future<void> _createCalendarEvent(String eventText) async {
    _executeAction('Creating calendar event: $eventText');
  }

  Future<void> _setReminder(String reminderText) async {
    _executeAction('Setting reminder: $reminderText');
  }

  void _fallbackAnalysis(String input) {
    List<QuickAction> actions = [];
    String dataType = _detectDataType(input);

    // Local fallback logic
    actions.add(QuickAction(
      icon: Icons.note_add,
      label: 'Save as Note',
      onTap: () => _saveNote(input, dataType),
      isPrimary: true,
    ));

    if (_isEmail(input)) {
      actions.addAll([
        QuickAction(
          icon: Icons.person_add,
          label: 'Add to Contacts',
          onTap: () => _executeAction('Adding email to contacts'),
        ),
        QuickAction(
          icon: Icons.email,
          label: 'Send Email',
          onTap: () => _executeAction('Opening email composer'),
        ),
        QuickAction(
          icon: Icons.copy,
          label: 'Copy Email',
          onTap: () => _copyToClipboard(input),
        ),
      ]);
    } else if (_isPhoneNumber(input)) {
      actions.addAll([
        QuickAction(
          icon: Icons.call,
          label: 'Call Number',
          onTap: () => _executeAction('Initiating call'),
        ),
        QuickAction(
          icon: Icons.message,
          label: 'Send SMS',
          onTap: () => _executeAction('Opening SMS'),
        ),
        QuickAction(
          icon: Icons.person_add,
          label: 'Save Contact',
          onTap: () => _executeAction('Saving to contacts'),
        ),
      ]);
    } else if (_isAddress(input)) {
      actions.addAll([
        QuickAction(
          icon: Icons.map,
          label: 'Open in Maps',
          onTap: () => _executeAction('Opening in maps'),
        ),
        QuickAction(
          icon: Icons.copy,
          label: 'Copy Address',
          onTap: () => _copyToClipboard(input),
        ),
      ]);
    } else {
      actions.addAll([
        QuickAction(
          icon: Icons.translate,
          label: 'Translate',
          onTap: () => _executeAction('Translating text'),
        ),
        QuickAction(
          icon: Icons.search,
          label: 'Search Web',
          onTap: () => _executeAction('Searching web'),
        ),
        QuickAction(
          icon: Icons.copy,
          label: 'Copy Text',
          onTap: () => _copyToClipboard(input),
        ),
      ]);
    }

    setState(() {
      _isProcessing = false;
      _quickActions = actions;
      _detectedDataType = dataType;
    });
  }

  bool _isEmail(String text) {
    return RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(text);
  }

  bool _isPhoneNumber(String text) {
    return RegExp(r'^[\+]?[1-9][\d]{3,14}$')
        .hasMatch(text.replaceAll(RegExp(r'[^\d+]'), ''));
  }

  bool _isAddress(String text) {
    return text.length > 20 &&
        (text.contains('street') ||
            text.contains('avenue') ||
            text.contains('road') ||
            text.contains('st') ||
            text.contains('ave') ||
            text.contains('rd') ||
            RegExp(r'\d+\s+\w+').hasMatch(text));
  }

  void _executeAction(String action) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(action),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.white, size: 20),
            SizedBox(width: 8),
            Text('Copied to clipboard'),
          ],
        ),
        backgroundColor: Colors.blue,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _showSettings() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => SettingsBottomSheet(
        onThemeChanged: widget.onThemeChanged,
      ),
    );
  }

  void _showNotes() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => NotesScreen(
          notes: _notes,
          onNoteDeleted: (noteId) {
            setState(() {
              _notes.removeWhere((note) => note.id == noteId);
            });
            _saveNotesToStorage();
          },
        ),
      ),
    );
  }

  void _saveNotesToStorage() async {
    final prefs = await SharedPreferences.getInstance();
    final notesJson = _notes.map((note) => json.encode(note.toJson())).toList();
    await prefs.setStringList('notes', notesJson);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Top Bar with Settings and Notes
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    onPressed: _showSettings,
                    icon: Icon(
                      Icons.person_outline,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
                      shape: const CircleBorder(),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome,
                          size: 18,
                          color: Theme.of(context).colorScheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'AIO LLM',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: Theme.of(context).colorScheme.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Stack(
                    children: [
                      IconButton(
                        onPressed: _showNotes,
                        icon: Icon(
                          Icons.note_outlined,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
                          shape: const CircleBorder(),
                        ),
                      ),
                      if (_notes.isNotEmpty)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              _notes.length > 99 ? '99+' : _notes.length.toString(),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onPrimary,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            // Main Content Area
            Expanded(
              child: _quickActions.isNotEmpty
                  ? _buildQuickActions()
                  : _buildCenterContent(),
            ),

            // Bottom Input Section
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).colorScheme.outline.withOpacity(0.2),
                    width: 1,
                  ),
                ),
              ),
              child: Row(
                children: [
                  // Text Input
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(25),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outline.withOpacity(0.3),
                        ),
                      ),
                      child: TextField(
                        controller: _inputController,
                        focusNode: _inputFocusNode,
                        maxLines: null,
                        textInputAction: TextInputAction.send,
                        decoration: InputDecoration(
                          hintText: 'Type anything...',
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 15,
                          ),
                          hintStyle: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                          ),
                        ),
                        onSubmitted: (_) => _processInput(),
                        onChanged: (value) => setState(() {}),
                      ),
                    ),
                  ),

                  const SizedBox(width: 12),

                  // Send Button
                  Container(
                    decoration: BoxDecoration(
                      color: _inputController.text.trim().isNotEmpty
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.outline.withOpacity(0.3),
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      onPressed: _inputController.text.trim().isNotEmpty && !_isProcessing
                          ? _processInput
                          : null,
                      icon: _isProcessing
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Theme.of(context).colorScheme.onPrimary,
                                ),
                              ),
                            )
                          : Icon(
                              Icons.arrow_upward,
                              color: _inputController.text.trim().isNotEmpty
                                  ? Theme.of(context).colorScheme.onPrimary
                                  : Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCenterContent() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // App Icon/Logo
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.auto_awesome,
                size: 40,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            
            const SizedBox(height: 24),
            
            // App Title
            Text(
              'AIO LLM',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            
            const SizedBox(height: 12),
            
            // Description
            Text(
              'Your AI-powered assistant for instant actions.\nType anything and get smart suggestions.',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7),
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            
            const SizedBox(height: 32),
            
            // Feature chips
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildFeatureChip('📧 Email'),
                _buildFeatureChip('📞 Phone'),
                _buildFeatureChip('📍 Address'),
                _buildFeatureChip('📝 Text'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withOpacity(0.2),
        ),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.8),
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildQuickActions() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with title and detection info
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Quick Actions',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (_detectedDataType.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.psychology,
                        size: 16,
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _detectedDataType,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          
          const SizedBox(height: 16),
          
          Expanded(
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 1.4,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: _quickActions.length,
              itemBuilder: (context, index) {
                final action = _quickActions[index];
                return ActionCard(action: action);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class QuickAction {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isPrimary;

  QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isPrimary = false,
  });
}

class ActionCard extends StatelessWidget {
  final QuickAction action;

  const ActionCard({super.key, required this.action});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: action.isPrimary ? 4 : 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: action.isPrimary
            ? BorderSide(
                color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                width: 2,
              )
            : BorderSide.none,
      ),
      child: InkWell(
        onTap: action.onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: action.isPrimary
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: LinearGradient(
                    colors: [
                      Theme.of(context).colorScheme.primaryContainer.withOpacity(0.1),
                      Theme.of(context).colorScheme.primaryContainer.withOpacity(0.05),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                )
              : null,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: action.isPrimary
                        ? Theme.of(context).colorScheme.primary.withOpacity(0.1)
                        : Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    action.icon,
                    size: 28,
                    color: action.isPrimary
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  action.label,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: action.isPrimary ? FontWeight.w600 : FontWeight.w500,
                    color: action.isPrimary
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Settings Bottom Sheet
class SettingsBottomSheet extends StatefulWidget {
  final Function(ThemeMode) onThemeChanged;

  const SettingsBottomSheet({super.key, required this.onThemeChanged});

  @override
  State<SettingsBottomSheet> createState() => _SettingsBottomSheetState();
}

class _SettingsBottomSheetState extends State<SettingsBottomSheet> {
  ThemeMode _currentThemeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    _loadThemeMode();
  }

  void _loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt('theme_mode') ?? 0;
    setState(() {
      _currentThemeMode = ThemeMode.values[themeIndex];
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.person,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Settings',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Customize your AIO LLM experience',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 32),

          // Theme Selection
          Text(
            'Appearance',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),

          _buildThemeOption(
            context,
            'Light',
            Icons.light_mode,
            ThemeMode.light,
          ),
          _buildThemeOption(
            context,
            'Dark',
            Icons.dark_mode,
            ThemeMode.dark,
          ),
          _buildThemeOption(
            context,
            'System',
            Icons.brightness_auto,
            ThemeMode.system,
          ),

          const SizedBox(height: 32),

          // About Section
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.auto_awesome,
                  size: 32,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 8),
                Text(
                  'AIO LLM',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Version 1.0.0',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'To use AI features, set your own Gemini API key in the settings.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'When you tap Share, the native share menu opens with your text.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),

          SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
        ],
      ),
    );
  }

  Widget _buildThemeOption(
    BuildContext context,
    String title,
    IconData icon,
    ThemeMode themeMode,
  ) {
    final isSelected = _currentThemeMode == themeMode;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () {
          setState(() {
            _currentThemeMode = themeMode;
          });
          widget.onThemeChanged(themeMode);
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isSelected
                ? Theme.of(context).colorScheme.primaryContainer
                : Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
            borderRadius: BorderRadius.circular(12),
            border: isSelected
                ? Border.all(
                    color: Theme.of(context).colorScheme.primary,
                    width: 2,
                  )
                : null,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                color: isSelected
                    ? Theme.of(context).colorScheme.onPrimaryContainer
                    : Theme.of(context).colorScheme.onSurface,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                    color: isSelected
                        ? Theme.of(context).colorScheme.onPrimaryContainer
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.check_circle,
                  color: Theme.of(context).colorScheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// Notes Screen
class NotesScreen extends StatelessWidget {
  final List<Note> notes;
  final Function(String) onNoteDeleted;

  const NotesScreen({
    super.key,
    required this.notes,
    required this.onNoteDeleted,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Notes'),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              '${notes.length}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: notes.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.note_outlined,
                    size: 64,
                    color: Theme.of(context).colorScheme.outline.withOpacity(0.5),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No notes yet',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Start typing something and save it as a note!',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: notes.length,
              itemBuilder: (context, index) {
                final note = notes[index];
                return NoteCard(
                  note: note,
                  onDelete: () => onNoteDeleted(note.id),
                );
              },
            ),
    );
  }
}

// Note Card Widget
class NoteCard extends StatelessWidget {
  final Note note;
  final VoidCallback onDelete;

  const NoteCard({
    super.key,
    required this.note,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    note.dataType,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  _formatDateTime(note.createdAt),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                  ),
                ),
                IconButton(
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(32, 32),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              note.content,
              style: Theme.of(context).textTheme.bodyLarge,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays > 0) {
      return '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }
}
