# Feature architecture

Search for the feature name under `lib/features` and `lib/core` first. Check
`lib/app/di/register_<feature>.dart` to see which implementation the app uses.

## Follow the create-topic path

Use `snake_case` file names under `lib/features/<name>/`. Add only the parts you need.

| Responsibility | Example in `lib/features/topics/` |
|---|---|
| Collect input and publish screen state | [CreateTopicCubit](../../lib/features/topics/presentation/cubits/create_topic_cubit.dart) |
| Run the operation | [CreateTopicUsecase](../../lib/features/topics/domain/usecases/create_topic_usecase.dart) |
| Define the contract | [TopicRepository](../../lib/features/topics/domain/repositories/topic_repository.dart) |
| Call the injected client and handle recovery | [ApiTopicRepository](../../lib/features/topics/data/repositories/api_topic_repository.dart) |

Name repositories for their data source. Use `Api` for an injected `ApiClient`
and `SharedPrefs` for preferences. The same API repository serves mock and live builds.
Return `AppResult` and map ordinary exceptions with [repositoryFailure](../../lib/core/api/repository_failure.dart).
Handle duplicate names in topic creation. Keep credential redaction in
`ApiServerRepository` and offline reads in `ApiIncidentRepository`.

Import shared models directly from `lib/core/models/`. Use `Topic` for creation defaults,
`isValidTopicName` for validation and `AccountCaps` for free limits. Keep wire names,
storage keys and diagnostic IDs stable when renaming Dart code. See the
[glossary](../glossary.md) for product terms.

## Reuse before adding

- Look in [di_reads.dart](../../lib/app/di/di_reads.dart) for lazy reads. Choose
  `sharedTopicsReader` for the current list, `refreshedTopicsReader` to refresh it
  or `repositoryTopicsReader` for a separate read that returns null on failure.
  Pass dependencies into core, domain and data constructors.
- Keep feature widgets in `presentation/widgets/`. Search `lib/design/components/`
  and `lib/design/tokens/` for shared controls and styles. See `AppEmptyState`,
  `AppWaitingFace` and [HistoryScreen](../../lib/features/history/presentation/history_screen.dart)
  for loading, refreshing, errors and filtered results.
- Use `PlatformCapabilities` for platform gates and `isAlarmPath` for alarm routes.

Run `make check-layers check-access check-l10n`, `make analyze` and `make test-changed`.
