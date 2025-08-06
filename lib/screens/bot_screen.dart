import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:lottie/lottie.dart';
import 'package:nexy/models/user_model.dart';
import 'package:nexy/screens/chat_screen.dart';
import 'package:nexy/services/matching_logic.dart';

class BotScreen extends StatefulWidget {
  const BotScreen({super.key});

  @override
  State<BotScreen> createState() => _BotScreenState();
}

class _BotScreenState extends State<BotScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  int _step = 0;
  String? _name;
  int? _age;
  String? _gender;
  String? _preferredGender;
  RangeValues _preferredAgeRange = const RangeValues(18, 30);
  List<String> _selectedInterests = [];
  List<UserModel> _matches = [];
  bool _isLoading = false;
  bool _showLoadingAnimation = true;
  UserModel? _currentUserModel;

  final List<String> _genders = ['Male', 'Female', 'Other'];
  final List<String> _allInterests = [
    'Music',
    'Travel',
    'Sports',
    'Movies',
    'Books',
    'Gaming',
    'Tech',
    'Cooking',
  ];

  List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _showInitialLoading();
  }

  void _showInitialLoading() async {
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) {
      setState(() {
        _showLoadingAnimation = false;
      });
      _initializeBot();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToBottom();
      });
    }
  }

  void _initializeBot() async {
    _currentUserModel = await _getCurrentUserModel();

    setState(() {
      _messages.add({
        'bot':
            '👋 Hi there! I\'m Harmony your AI matchmaker! Let\'s make sure your profile is complete...',
      });
    });

    await Future.delayed(const Duration(milliseconds: 800));

    // Check what information we need to collect
    if (_currentUserModel == null ||
        _currentUserModel!.name.isEmpty ||
        _currentUserModel!.name == 'Unknown User') {
      _askForName();
    } else if (_currentUserModel!.gender == null) {
      _askForGender();
    } else if (_currentUserModel!.preferredGender == null) {
      _askForPreferredGender();
    } else if (_currentUserModel!.age == 0) {
      _askForAge();
    } else if (_currentUserModel!.interests.isEmpty) {
      _askForInterests();
    } else {
      _startMatching();
    }
  }

  Future<void> _signOut() async {
    try {
      await _auth.signOut();
      // Add navigation to login screen if needed
      // Navigator.of(context).pushReplacementNamed('/login');
    } catch (e) {
      print('Error signing out: $e');
    }
  }

  void _askForName() {
    setState(() {
      _messages.add({
        'bot':
            'First, what should I call you? (This will be visible to others)',
      });
      _step = 1;
    });
  }

  void _askForGender() {
    setState(() {
      _messages.add({'bot': 'How do you identify?', 'options': _genders});
      _step = 2;
    });
  }

  void _askForPreferredGender() {
    setState(() {
      _messages.add({
        'bot': 'What gender are you interested in meeting?',
        'options': _genders,
      });
      _step = 3;
    });
  }

  void _askForAge() {
    setState(() {
      _messages.add({
        'bot': 'How young are you at heart? (Your age between 18-100)',
      });
      _step = 4;
    });
  }

  void _askForInterests() {
    setState(() {
      _messages.add({
        'bot': 'What makes you tick? Select at least 2 interests:',
        'options': _allInterests,
      });
      _step = 5;
    });
  }

  void _startMatching() {
    setState(() {
      _messages.add({
        'bot': '🎉 Your profile is complete! Let\'s find your perfect match...',
      });
      _step = 6;
    });
    _findMatches();
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _nextStep(String userInput) async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return;

    setState(() {
      _messages.add({'user': userInput});
      _scrollToBottom();
    });

    if (_step == 1) {
      if (userInput.trim().isEmpty) {
        setState(() {
          _messages.add({'bot': 'Come on, everyone has a name! Try again:'});
        });
        return;
      }

      setState(() {
        _name = userInput.trim();
      });

      await _saveUserData();

      if (_currentUserModel?.gender == null) {
        _askForGender();
      } else if (_currentUserModel?.preferredGender == null) {
        _askForPreferredGender();
      } else if (_currentUserModel?.age == 0) {
        _askForAge();
      } else if ((_currentUserModel?.interests.isEmpty ?? true)) {
        _askForInterests();
      } else {
        _startMatching();
      }
    } else if (_step == 2 || _step == 3) {
      if (!_genders.contains(userInput)) {
        setState(() {
          _messages.add({'bot': 'Please select one of the options above 👆'});
        });
        return;
      }

      if (_step == 2) {
        _gender = userInput;
      } else {
        _preferredGender = userInput;
      }

      await _saveUserData();

      if (_step == 2 && (_currentUserModel?.preferredGender == null)) {
        _askForPreferredGender();
      } else if (_currentUserModel?.age == 0) {
        _askForAge();
      } else if ((_currentUserModel?.interests.isEmpty ?? true)) {
        _askForInterests();
      } else {
        _startMatching();
      }
    } else if (_step == 4) {
      final age = int.tryParse(userInput);
      if (age == null || age < 18 || age > 100) {
        setState(() {
          _messages.add({'bot': 'Please enter a valid age between 18 and 100'});
        });
        return;
      }

      setState(() {
        _age = age;
        _preferredAgeRange = RangeValues(
          (age - 5).clamp(18, 100).toDouble(),
          (age + 5).clamp(18, 100).toDouble(),
        );
      });

      await _saveUserData();

      if ((_currentUserModel?.interests.isEmpty ?? true)) {
        _askForInterests();
      } else {
        _startMatching();
      }
    }

    _inputController.clear();
  }

  Future<void> _saveUserData() async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return;

    setState(() => _isLoading = true);

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .set({
        'uid': currentUser.uid,
        'name': _name ??
            _currentUserModel?.name ??
            currentUser.displayName ??
            'User',
        'email': currentUser.email ?? '',
        'age': _age ?? _currentUserModel?.age ?? 0,
        'gender': _gender ?? _currentUserModel?.gender,
        'preferredGender':
            _preferredGender ?? _currentUserModel?.preferredGender,
        'interests': _selectedInterests.isNotEmpty
            ? _selectedInterests
            : _currentUserModel?.interests ?? [],
        'preferredAgeRange': {
          'min': _preferredAgeRange.start.toInt(),
          'max': _preferredAgeRange.end.toInt(),
        },
        'lastUpdated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _currentUserModel = await _getCurrentUserModel();
    } catch (e) {
      print('Error saving user data: $e');
      setState(() {
        _messages.add({
          'bot':
              'Oops! Something went wrong saving your info. Let me try again...',
        });
      });
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _findMatches() async {
    setState(() => _isLoading = true);
    final currentUser = await _getCurrentUserModel();
    if (currentUser == null) return;

    List<UserModel> matches = await MatchingLogic.findMatches(currentUser);

    if (matches.isEmpty) {
      matches = await _getClosestOppositeGenderProfiles(currentUser);
      setState(() {
        _messages.add({
          'bot':
              'No perfect matches yet 😞. Here are some people you might like:',
        });
      });
    } else {
      setState(() {
        _messages.add({
          'bot': '💖 Found ${matches.length} great matches for you:',
        });
      });
    }

    for (var match in matches) {
      await MatchingLogic.saveMatch(currentUser, match);
    }

    setState(() {
      _matches = matches;
      _isLoading = false;
    });
    _scrollToBottom();
  }

  Future<UserModel?> _getCurrentUserModel() async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return null;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .get();
      return doc.exists ? UserModel.fromFirestore(doc) : null;
    } catch (e) {
      print('Error getting user model: $e');
      return null;
    }
  }

  Future<List<UserModel>> _getClosestOppositeGenderProfiles(
    UserModel currentUser,
  ) async {
    try {
      if (currentUser.preferredGender == null) return [];

      final query = await FirebaseFirestore.instance
          .collection('users')
          .where('gender', isEqualTo: currentUser.preferredGender)
          .where('age', isGreaterThanOrEqualTo: currentUser.age - 10)
          .where('age', isLessThanOrEqualTo: currentUser.age + 10)
          .where(FieldPath.documentId, isNotEqualTo: currentUser.uid)
          .limit(5)
          .get();

      return query.docs.map((doc) => UserModel.fromFirestore(doc)).toList();
    } catch (e) {
      print('Error getting opposite gender profiles: $e');
      return [];
    }
  }

  void _navigateToChat(UserModel match) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatScreen(
          currentUserId: _auth.currentUser?.uid ?? '',
          receiverId: match.uid,
          receiverEmail: match.email,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Harmony Matchmaker'),
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _signOut,
            tooltip: 'Logout',
          ),
        ],
      ),
      body: _showLoadingAnimation
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Lottie.asset(
                    'assets/animations/love is blind.json',
                    width: 300,
                    height: 300,
                    fit: BoxFit.cover,
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Preparing your matchmaking experience...',
                    style: TextStyle(fontSize: 18),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length + _matches.length,
                    itemBuilder: (ctx, i) {
                      if (i < _messages.length) {
                        final message = _messages[i];
                        if (message.containsKey('bot') &&
                            message['bot'] != null) {
                          return _buildBotMessage(message['bot']!, colorScheme);
                        } else if (message.containsKey('user') &&
                            message['user'] != null) {
                          return _buildUserMessage(
                            message['user']!,
                            colorScheme,
                          );
                        }
                      } else {
                        final matchIndex = i - _messages.length;
                        if (matchIndex < _matches.length) {
                          return _buildMatchCard(
                            _matches[matchIndex],
                            colorScheme,
                          );
                        }
                      }
                      return const SizedBox.shrink();
                    },
                  ),
                ),
                if (_isLoading) const LinearProgressIndicator(),
                if ((_step == 2 || _step == 3) &&
                    _messages.isNotEmpty &&
                    _messages.last.containsKey('options'))
                  _buildOptionsSelector(
                    _messages.last['options'] as List<String>,
                  ),
                if (_step == 5) _buildInterestSelector(colorScheme),
                if (_step == 4) _buildAgeRangeSelector(),
                if (_step == 1 || _step == 4) _buildInputField(),
                if (_step >= 6 && _matches.isEmpty) _buildFindMatchesButton(),
              ],
            ),
    );
  }

  Widget _buildOptionsSelector(List<String> options) {
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Wrap(
        spacing: 8,
        children: options.map((option) {
          return ChoiceChip(
            label: Text(option),
            selected: false,
            onSelected: (_) => _nextStep(option),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildBotMessage(String text, ColorScheme colorScheme) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: colorScheme.surfaceVariant,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(text, style: const TextStyle(fontSize: 16)),
      ),
    );
  }

  Widget _buildUserMessage(String text, ColorScheme colorScheme) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: colorScheme.primary.withOpacity(0.2),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(text, style: const TextStyle(fontSize: 16)),
      ),
    );
  }

  Widget _buildMatchCard(UserModel match, ColorScheme colorScheme) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          child: Text(match.initials),
        ),
        title: Text(match.name),
        subtitle: Text('${match.age} • ${match.interests.take(2).join(', ')}'),
        trailing: IconButton(
          icon: Icon(Icons.chat, color: colorScheme.primary),
          onPressed: () => _navigateToChat(match),
        ),
        onTap: () => _navigateToChat(match),
      ),
    );
  }

  Widget _buildAgeRangeSelector() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Preferred Age: ${_preferredAgeRange.start.toInt()} - ${_preferredAgeRange.end.toInt()}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ),
        RangeSlider(
          values: _preferredAgeRange,
          min: 18,
          max: 100,
          divisions: 82,
          labels: RangeLabels(
            _preferredAgeRange.start.round().toString(),
            _preferredAgeRange.end.round().toString(),
          ),
          onChanged: (newRange) =>
              setState(() => _preferredAgeRange = newRange),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: ElevatedButton(
            onPressed: () => _nextStep(
              'Age range: ${_preferredAgeRange.start.toInt()}-${_preferredAgeRange.end.toInt()}',
            ),
            child: const Text('Confirm Age Range'),
          ),
        ),
      ],
    );
  }

  Widget _buildInterestSelector(ColorScheme colorScheme) {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.all(8.0),
          child: Text('Select your interests:'),
        ),
        Wrap(
          spacing: 8,
          children: _allInterests.map((interest) {
            final isSelected = _selectedInterests.contains(interest);
            return FilterChip(
              label: Text(interest),
              selected: isSelected,
              selectedColor: colorScheme.secondary,
              onSelected: (selected) {
                setState(() {
                  if (selected) {
                    _selectedInterests.add(interest);
                  } else {
                    _selectedInterests.remove(interest);
                  }
                });
              },
            );
          }).toList(),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: ElevatedButton(
            onPressed: _selectedInterests.length < 2
                ? null
                : () {
                    _nextStep(
                      'Selected ${_selectedInterests.length} interests',
                    );
                    _saveUserData().then((_) => _startMatching());
                  },
            child: const Text('Continue'),
          ),
        ),
      ],
    );
  }

  Widget _buildInputField() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _inputController,
              decoration: InputDecoration(
                hintText: _step == 1 ? 'Your name' : 'Your age',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              keyboardType:
                  _step == 4 ? TextInputType.number : TextInputType.text,
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.send),
            onPressed: () {
              final input = _inputController.text.trim();
              if (input.isNotEmpty) _nextStep(input);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFindMatchesButton() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ElevatedButton.icon(
        onPressed: _findMatches,
        icon: const Icon(Icons.search),
        label: const Text('Find More Matches'),
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(double.infinity, 50),
        ),
      ),
    );
  }
}
