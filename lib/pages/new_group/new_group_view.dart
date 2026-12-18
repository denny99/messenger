// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/provisioning.dart';
import 'package:fluffychat/pages/new_group/group_home.dart';
import 'package:fluffychat/pages/new_group/group_home_view.dart';
import 'package:fluffychat/pages/new_group/new_group.dart';
import 'package:fluffychat/person_chat/disappearing_timer.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/layouts/max_width_body.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

class NewGroupView extends StatelessWidget {
  final NewGroupController controller;

  const NewGroupView(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: Center(
          child: BackButton(
            onPressed: controller.loading ? null : Navigator.of(context).pop,
          ),
        ),
        centerTitle: true,
        title: SegmentedButton<CreateGroupType>(
          selected: {controller.createGroupType},
          onSelectionChanged: controller.loading
              ? null
              : controller.setCreateGroupType,
          segments: [
            ButtonSegment(
              value: CreateGroupType.group,
              label: Text(L10n.of(context).group),
            ),
            ButtonSegment(
              value: CreateGroupType.space,
              label: Text(L10n.of(context).space),
            ),
          ],
        ),

        actionsPadding: EdgeInsets.symmetric(horizontal: 12),
      ),
      body: MaxWidthBody(child: _form(context)),
    );
  }

  // Messenger: das Formular, angepasst an Matrix oder das gewählte Netz.
  Widget _form(BuildContext context) {
    final theme = Theme.of(context);

    final avatar = controller.avatar;
    final space = controller.space;
    final filter = controller.searchController.text.trim().toLowerCase();
    final home = controller.home;
    final bridged = controller.bridged;
    final type = controller.groupType;
    final disappearingCap = controller.disappearingCapability;
    final nameMax = bridged ? type!.name.maxLength : 0;
    return Column(
      children: <Widget>[
        if (space != null)
          Material(
            color: theme.colorScheme.tertiaryContainer,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Text(
                  L10n.of(context).willBeCreatedInSpace(
                    space.getLocalizedDisplayname(
                      MatrixLocals(L10n.of(context)),
                    ),
                  ),
                  style: TextStyle(
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                ),
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            controller.createGroupType == CreateGroupType.space
                ? L10n.of(context).newSpace
                : L10n.of(context).newGroup,
            style: theme.textTheme.titleLarge,
          ),
        ),
        // Messenger: Kanal der Gruppe über dem Namen, dann Konto und
        // Gruppentyp (Wunsch von Denny, 16.12.2026).
        // Messenger: Felder, die vom Kanal abhängen, klappen auf und zu,
        // statt zu springen.
        MotionReveal(
          child:
              !(controller.createGroupType == CreateGroupType.group &&
                  home != null)
              ? null
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: GroupChannelField(
                    homes: controller.availableHomes,
                    selected: home,
                    loading: controller.homesLoading,
                    onChanged: controller.loading
                        ? null
                        : controller.selectHome,
                  ),
                ),
        ),
        MotionReveal(
          child: !(bridged && home!.accounts.length > 1)
              ? null
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: DropdownButtonFormField<String>(
                    initialValue: controller.accountId,
                    decoration: InputDecoration(
                      labelText: home.isMail
                          ? L10n.of(context).contactsEmailSendFrom
                          : L10n.of(context).account,
                    ),
                    items: [
                      for (final account in home.accounts)
                        DropdownMenuItem(
                          value: account.id,
                          child: Text(
                            account.detail == null
                                ? account.title
                                : '${account.title} (${account.detail})',
                          ),
                        ),
                    ],
                    onChanged: controller.loading
                        ? null
                        : controller.setAccount,
                  ),
                ),
        ),
        MotionReveal(
          child: !(bridged && home!.types.length > 1)
              ? null
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: SegmentedButton<BridgeGroupType>(
                    selected: {type!},
                    onSelectionChanged: controller.loading
                        ? null
                        : (s) => controller.setGroupType(s.single),
                    segments: [
                      for (final t in home.types)
                        ButtonSegment(
                          value: t,
                          label: Text(groupTypeLabel(L10n.of(context), t)),
                        ),
                    ],
                  ),
                ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller.nameController,
                  autocorrect: false,
                  readOnly: controller.loading,
                  // Messenger: Länge laut Bridge (WhatsApp: 100).
                  maxLength: nameMax > 0 ? nameMax : null,
                  decoration: InputDecoration(
                    hintText:
                        controller.createGroupType == CreateGroupType.space
                        ? L10n.of(context).spaceName
                        : bridged && type!.name.required
                        ? L10n.of(context).newGroupNameRequired
                        : L10n.of(context).groupName,
                  ),
                ),
              ),
              // Messenger: Bild nur, wo die Bridge es beim Anlegen nimmt.
              if (controller.avatarAllowed) ...[
                const SizedBox(width: 16),
                InkWell(
                  borderRadius: BorderRadius.circular(Avatar.defaultSize / 2),
                  onTap: controller.loading ? null : controller.selectPhoto,
                  child: CircleAvatar(
                    radius: Avatar.defaultSize / 2,
                    // Messenger: Das gewählte Bild blendet über das Symbol.
                    child: MotionSwitcher(
                      child: avatar == null
                          ? const Icon(
                              Icons.add_a_photo_outlined,
                              key: ValueKey('no-avatar'),
                            )
                          : ClipRRect(
                              key: ObjectKey(avatar),
                              borderRadius: BorderRadius.circular(90),
                              child: Image.memory(
                                avatar,
                                width: Avatar.defaultSize,
                                height: Avatar.defaultSize,
                                fit: BoxFit.cover,
                              ),
                            ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 12),
            ],
          ),
        ),
        // Messenger: weitere Felder laut Bridge.
        MotionReveal(
          child: !(bridged && (type!.topic.allowed || type.topic.required))
              ? null
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: TextField(
                    controller: controller.topicController,
                    readOnly: controller.loading,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: type.topic.maxLength > 0
                        ? type.topic.maxLength
                        : null,
                    decoration: InputDecoration(
                      hintText: type.topic.required
                          ? L10n.of(context).newGroupDescriptionRequired
                          : L10n.of(context).newGroupFieldDescription,
                    ),
                  ),
                ),
        ),
        MotionReveal(
          child:
              !(bridged && (type!.username.allowed || type.username.required))
              ? null
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: TextField(
                    controller: controller.usernameController,
                    readOnly: controller.loading,
                    autocorrect: false,
                    maxLength: type.username.maxLength > 0
                        ? type.username.maxLength
                        : null,
                    decoration: InputDecoration(
                      hintText: type.username.required
                          ? L10n.of(context).newGroupPublicNameRequired
                          : L10n.of(context).newGroupPublicNameOptional,
                    ),
                  ),
                ),
        ),
        MotionReveal(
          child: disappearingCap == null
              ? null
              : ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: Text(L10n.of(context).disappearingTitle),
                  trailing: DropdownButton<DisappearingPreset>(
                    value: controller.disappearing,
                    onChanged: controller.loading
                        ? null
                        : controller.setDisappearing,
                    items: [
                      for (final p in disappearingCap.presets)
                        DropdownMenuItem(
                          value: p,
                          child: Text(p.label(L10n.of(context))),
                        ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 16),
        // Messenger: Öffentlich und Verschlüsselung gibt es nur bei
        // Matrix; im Netz entscheidet die Bridge.
        MotionReveal(
          child: bridged
              ? null
              : Column(
                  children: [
                    SwitchListTile.adaptive(
                      title: Text(
                        controller.createGroupType == CreateGroupType.space
                            ? L10n.of(context).spaceIsPublic
                            : L10n.of(context).groupIsPublic,
                      ),
                      value: controller.publicGroup,
                      onChanged: controller.loading
                          ? null
                          : controller.setPublicGroup,
                    ),
                    AnimatedSize(
                      duration: FluffyThemes.animationDuration,
                      curve: FluffyThemes.animationCurve,
                      child: controller.publicGroup
                          ? SwitchListTile.adaptive(
                              title: Text(
                                L10n.of(context).groupCanBeFoundViaSearch,
                              ),
                              value: controller.groupCanBeFound,
                              onChanged: controller.loading
                                  ? null
                                  : controller.setGroupCanBeFound,
                            )
                          : const SizedBox.shrink(),
                    ),
                    AnimatedSize(
                      duration: FluffyThemes.animationDuration,
                      curve: FluffyThemes.animationCurve,
                      child: controller.createGroupType == CreateGroupType.space
                          ? const SizedBox.shrink()
                          : SwitchListTile.adaptive(
                              title: Text(
                                L10n.of(context).enableEncryption,
                                style: TextStyle(
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                              value: !controller.publicGroup,
                              onChanged: null,
                            ),
                    ),
                  ],
                ),
        ),
        AnimatedSize(
          duration: FluffyThemes.animationDuration,
          curve: FluffyThemes.animationCurve,
          child: controller.createGroupType == CreateGroupType.space
              ? ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 32),
                  trailing: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16.0),
                    child: Icon(Icons.info_outlined),
                  ),
                  subtitle: Text(L10n.of(context).newSpaceDescription),
                )
              : const SizedBox.shrink(),
        ),
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                backgroundColor: controller.loading
                    ? theme.colorScheme.primary.withAlpha(128)
                    : theme.colorScheme.primary,
                foregroundColor: theme.colorScheme.onPrimary,
                disabledBackgroundColor: theme.colorScheme.primaryContainer,
              ),
              onPressed: controller.loading ? null : controller.submitAction,
              label: Text(L10n.of(context).create),
              icon: controller.loading
                  ? SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                    )
                  : null,
            ),
          ),
        ),
        Divider(height: 32),
        Padding(
          padding: EdgeInsets.all(16),
          child: TextField(
            controller: controller.searchController,
            readOnly: controller.loading,
            onChanged: controller.onSearchTextChanged,
            decoration: InputDecoration(
              filled: true,
              fillColor: theme.colorScheme.secondaryContainer,
              border: OutlineInputBorder(
                borderSide: BorderSide.none,
                borderRadius: BorderRadius.circular(99),
              ),
              // Messenger: bei Mail auch Adressen von Hand; beim Space
              // werden die eigenen Chats gesucht.
              hintText: controller.createGroupType == CreateGroupType.space
                  ? L10n.of(context).newGroupSearchChats
                  : controller.network == ChatNetwork.email
                  ? L10n.of(context).newGroupSearchMailHint
                  : L10n.of(context).searchForUsers,
              prefixIcon: Icon(Icons.search_outlined),
              suffixIcon: controller.isSearching
                  ? CircularProgressIndicator.adaptive()
                  : controller.searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon: Icon(Icons.close),
                      onPressed: controller.cancelSearch,
                      tooltip: L10n.of(context).cancel,
                    ),
            ),
          ),
        ),
        // Messenger: beim Space die eigenen Chats zum Einsortieren.
        if (controller.createGroupType == CreateGroupType.space)
          _SpaceChatList(controller, filter)
        else ...[
          AnimatedContainer(
            duration: FluffyThemes.animationDuration,
            curve: FluffyThemes.animationCurve,
            height: controller.selectedUsers.isEmpty ? 0 : 52,
            child: ListView.separated(
              padding: EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: .horizontal,
              itemCount: controller.selectedUsers.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final profile = controller.selectedUsers[i];
                final name = profile.name;
                return FilterChip(
                  avatar: _CandidateAvatar(profile, size: 20),
                  label: Text(name),
                  onDeleted: () => controller.toggleUser(profile),
                  onSelected: (_) {},
                );
              },
            ),
          ),
          // Messenger: Hinweis, wenn im Netz noch niemand da ist.
          if (controller.foundUsers.isEmpty &&
              filter.isEmpty &&
              controller.network != ChatNetwork.matrix)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                controller.network == ChatNetwork.email
                    ? L10n.of(context).newGroupNobodyMail
                    : L10n.of(context).newGroupNobodyIn(
                        controller.network.displayName(L10n.of(context)),
                      ),
                textAlign: TextAlign.center,
              ),
            ),
          ListView.builder(
            shrinkWrap: true,
            physics: NeverScrollableScrollPhysics(),
            itemCount: controller.foundUsers.length,
            itemBuilder: (context, i) {
              final profile = controller.foundUsers[i];
              final isSelected = controller.selectedUsers.contains(profile);
              // Messenger: Suche über Name, ID, Nummer und Person.
              if (!profile.matches(filter)) {
                return const SizedBox.shrink();
              }

              return CheckboxListTile.adaptive(
                checkboxShape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(90),
                ),
                checkboxScaleFactor:
                    {
                      TargetPlatform.iOS,
                      TargetPlatform.macOS,
                    }.contains(defaultTargetPlatform)
                    ? 1.5
                    : 1.0,
                controlAffinity: ListTileControlAffinity.trailing,
                secondary: _CandidateAvatar(profile),
                title: Text(profile.name, maxLines: 1, overflow: .ellipsis),
                subtitle: profile.detail == null
                    ? null
                    : Text(profile.detail!, maxLines: 1, overflow: .ellipsis),
                value: isSelected,
                onChanged:
                    controller.loading ||
                        (!isSelected &&
                            controller.selectedUsers.length >=
                                controller.maxParticipants)
                    ? null
                    : (_) => controller.toggleUser(profile),
              );
            },
          ),
        ],
      ],
    );
  }
}

/// Messenger (Space): die eigenen Chats, je Person einer wie in der
/// Chatliste, zum Einsortieren in den neuen Space. Die Netze stehen als
/// Logos und lassen sich wie bei den Kontakten mit Pills filtern.
class _SpaceChatList extends StatefulWidget {
  final NewGroupController controller;
  final String filter;

  const _SpaceChatList(this.controller, this.filter);

  @override
  State<_SpaceChatList> createState() => _SpaceChatListState();
}

class _SpaceChatListState extends State<_SpaceChatList> {
  ChatNetwork? _network;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final filter = widget.filter;
    final client = Matrix.of(context).client;
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    return ValueListenableBuilder(
      // Neu zeichnen, sobald der Index der Personen fertig ist.
      valueListenable: PersonChats.of(client).index,
      builder: (context, _, _) {
        final matching = [
          for (final chat in controller.spaceChats)
            if (filter.isEmpty || chat.name.toLowerCase().contains(filter))
              chat,
        ];
        // Pills nur für Netze, in denen es unter den Treffern einen Chat gibt
        // (das gewählte bleibt, damit man es wieder abwählen kann).
        final networks = [
          for (final n in ChatNetwork.values)
            if (n == _network || matching.any((c) => c.networks.contains(n))) n,
        ];
        final network = _network;
        final chats = network == null
            ? matching
            : matching.where((c) => c.networks.contains(network)).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (networks.length > 1 || network != null)
              SizedBox(
                height: 40,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final n in networks)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Center(
                          child: FilterChip(
                            selected: n == network,
                            showCheckmark: false,
                            avatar: NetworkLogo(n),
                            label: Text(n.displayName(l10n)),
                            onSelected: (_) => setState(
                              () => _network = n == network ? null : n,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(
                controller.selectedChats.isEmpty
                    ? l10n.newGroupSpaceChatsTitle
                    : l10n.newGroupChatsSelected(
                        controller.selectedChats.length,
                      ),
                style: theme.textTheme.labelLarge,
              ),
            ),
            for (final chat in chats)
              CheckboxListTile.adaptive(
                checkboxShape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(90),
                ),
                controlAffinity: ListTileControlAffinity.trailing,
                secondary: chat.isRoomOnly
                    ? Avatar(
                        mxContent: chat.chats.first.room.avatar,
                        name: chat.name,
                      )
                    : PersonAvatar(chat.person!),
                title: Text(chat.name, maxLines: 1, overflow: .ellipsis),
                subtitle: Align(
                  alignment: Alignment.centerLeft,
                  child: NetworkLogoStack(
                    networks: chat.networks,
                    ringColor: theme.colorScheme.surface,
                  ),
                ),
                value: controller.selectedChats.contains(chat.key),
                onChanged: controller.loading
                    ? null
                    : (_) => controller.toggleChat(chat),
              ),
          ],
        );
      },
    );
  }
}

// Messenger: Bild aus dem Adressbuch, sonst das aus dem Chat.
class _CandidateAvatar extends StatelessWidget {
  final GroupCandidate candidate;
  final double size;

  const _CandidateAvatar(this.candidate, {this.size = Avatar.defaultSize});

  @override
  Widget build(BuildContext context) {
    final person = candidate.person;
    if (person != null && person.thumbnail != null) {
      return PersonAvatar(person, size: size);
    }
    return Avatar(
      name: candidate.name,
      mxContent: candidate.avatarUrl,
      size: size,
    );
  }
}
