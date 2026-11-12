import React, { useState } from 'react';
import { Alert, Pressable, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api } from '../../../src/api/session';
import { asMessage } from '../../../src/api/client';
import { ASSESSMENT_DOMAINS } from '../../../src/data/assessmentCatalog';
import {
  buildAssessment,
  type AssessmentAnswers,
  type AssessmentType,
  type AssessmentAnswer,
} from '../../../src/api/assessmentAuthoring';
import {
  Action,
  AppHeader,
  Heading,
  InlineError,
  Input,
  NoticeBanner,
  Panel,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../../src/components/Ui';
import { color, radius, typography } from '../../../src/theme/tokens';
import { useSafeBack } from '../../../src/navigation/back';

const types: AssessmentType[] = ['initial', 'monthly', 'quarterly'];
const scoreNames = ['Not present', 'Emerging', 'Partial', 'Independent'];

function Chips<T extends string | number>({
  values,
  chosen,
  onSelect,
  label,
}: {
  values: readonly T[];
  chosen: T | undefined;
  onSelect: (v: T) => void;
  label: (v: T) => string;
}) {
  return (
    <View style={localStyles.chipGroup}>
      {values.map((v) => {
        const isSelected = chosen === v;
        return (
          <Pressable
            key={String(v)}
            accessibilityRole="radio"
            accessibilityState={{ checked: isSelected }}
            onPress={() => onSelect(v)}
            style={[
              localStyles.chip,
              isSelected && localStyles.chipSelected,
            ]}
          >
            <Text
              style={[
                localStyles.chipText,
                isSelected && localStyles.chipTextSelected,
              ]}
            >
              {label(v)}
            </Text>
          </Pressable>
        );
      })}
    </View>
  );
}

export default function AssessmentNew() {
  const { childId } = useLocalSearchParams<{ childId: string }>();
  const child = typeof childId === 'string' ? childId : '';
  const { state } = useAuth();
  const router = useRouter();
  const goBack = useSafeBack();
  const [formChild] = useState(child);
  const [page, setPage] = useState(0);
  const [type, setType] = useState<AssessmentType>('initial');
  const [answers, setAnswers] = useState<AssessmentAnswers>({});
  const [notes, setNotes] = useState('');
  const [busy, setBusy] = useState(false);
  const [saved, setSaved] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [result, setResult] = useState<Record<string, unknown> | null>(null);

  if (state.user?.role !== 'therapist') {
    return (
      <Screen>
        <AppHeader title="Access Restricted" onBack={goBack} />
        <Heading
          title="Therapist Access Required"
          description="Only assigned therapists may conduct and submit clinical developmental assessments."
        />
      </Screen>
    );
  }

  if (child !== formChild) {
    return (
      <Screen>
        <AppHeader title="Session Error" onBack={goBack} />
        <Heading
          title="Child Record Changed"
          description="Please reopen the assessment wizard from the correct child profile."
        />
      </Screen>
    );
  }

  const domain = ASSESSMENT_DOMAINS[page];

  function change(domainKey: string, key: string, value: AssessmentAnswer | null) {
    setAnswers((prev) => {
      const section = { ...prev[domainKey] };
      if (value === null) delete section[key];
      else section[key] = value;
      return { ...prev, [domainKey]: section };
    });
    setError(null);
  }

  function selected(key: string): AssessmentAnswer | undefined {
    return domain ? answers[domain.key]?.[key] : undefined;
  }

  async function submit() {
    let payload: ReturnType<typeof buildAssessment>;
    try {
      payload = buildAssessment(child, type, answers, notes);
    } catch (e) {
      setError(asMessage(e));
      return;
    }
    Alert.alert(
      'Submit Clinical Assessment?',
      'The backend calculates developmental scores and creates an immutable clinical record. Ensure all measured items reflect observed abilities before continuing.',
      [
        { text: 'Review again', style: 'cancel' },
        { text: 'Submit assessment', onPress: () => void save(payload) },
      ]
    );
  }

  async function save(payload: ReturnType<typeof buildAssessment>) {
    if (busy || saved) return;
    setBusy(true);
    setError(null);
    try {
      const response = await api.post<Record<string, unknown>>('/assessments', payload);
      setSaved(true);
      setResult(response);
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  const measured = Object.values(answers).reduce(
    (n, rows) => n + Object.keys(rows).length,
    0
  );

  return (
    <Screen>
      <AppHeader
        title="Developmental Assessment"
        subtitle={`Step ${page + 1} of ${ASSESSMENT_DOMAINS.length + 1}`}
        onBack={() => {
          if (page > 0) setPage((p) => p - 1);
          else goBack();
        }}
      />

      <Heading
        eyebrow="Therapist Clinical Tool"
        title="15-Domain Assessment Wizard"
        description="Structured developmental evaluation covering 15 standardized pediatric domains. Unobserved items are intentionally left unmeasured."
      />

      {saved ? (
        <Panel style={{ padding: 18, gap: 12 }}>
          <Tag tone="green">Assessment Saved to Cloud</Tag>
          <Text style={styles.body}>
            The assessment was successfully registered and normalized by the clinical engine.
            Overall developmental score: {String(result?.overall_score_pct ?? 'Calculated in report')}%.
          </Text>
          <Action
            label="View Assessment History"
            onPress={() =>
              router.replace({ pathname: '/(app)/child/[id]', params: { id: child } })
            }
          />
        </Panel>
      ) : (
        <>
          {/* Progress Header */}
          <Panel style={localStyles.progressPanel}>
            <View style={localStyles.progressMeta}>
              <Text style={localStyles.stepText}>
                {domain ? domain.title : 'Final Review'}
              </Text>
              <Text style={localStyles.itemCountText}>
                {measured} items measured
              </Text>
            </View>
            <View style={localStyles.progressTrack}>
              <View
                style={[
                  localStyles.progressFill,
                  {
                    width: `${Math.round(((page + 1) / (ASSESSMENT_DOMAINS.length + 1)) * 100)}%`,
                  },
                ]}
              />
            </View>
          </Panel>

          {page === 0 && (
            <Panel style={{ marginBottom: 12 }}>
              <SectionHeading>Assessment Classification</SectionHeading>
              <Chips
                values={types}
                chosen={type}
                onSelect={setType}
                label={(v) => `${v.charAt(0).toUpperCase() + v.slice(1)} Evaluation`}
              />
            </Panel>
          )}

          {domain ? (
            <>
              <SectionHeading count={domain.items.length}>{domain.title}</SectionHeading>
              {domain.items.map((item) => {
                const answer = selected(item.key);
                return (
                  <Panel key={item.key} style={localStyles.questionCard}>
                    <Text style={localStyles.questionLabel}>{item.label}</Text>

                    {domain.type === 'standard' ? (
                      <Chips
                        values={[0, 1, 2, 3]}
                        chosen={
                          'score' in (answer ?? {})
                            ? (answer as { score: number }).score
                            : undefined
                        }
                        onSelect={(score) => change(domain.key, item.key, { score })}
                        label={(v) => `${v} · ${scoreNames[v]}`}
                      />
                    ) : domain.type === 'behavioral' ? (
                      <>
                        <Chips
                          values={['present', 'absent'] as const}
                          chosen={
                            answer && 'present' in answer
                              ? answer.present
                                ? 'present'
                                : 'absent'
                              : undefined
                          }
                          onSelect={(value) =>
                            change(
                              domain.key,
                              item.key,
                              value === 'present'
                                ? { present: true, intensity: 3, frequency: 'weekly', triggers: '' }
                                : { present: false }
                            )
                          }
                          label={(v) => (v === 'present' ? 'Observed / Present' : 'Not Observed')}
                        />
                        {answer && 'present' in answer && answer.present && (
                          <View style={localStyles.subQuestionBlock}>
                            <Text style={styles.fieldLabel}>Intensity (0–5)</Text>
                            <Chips
                              values={[0, 1, 2, 3, 4, 5]}
                              chosen={answer.intensity}
                              onSelect={(intensity) =>
                                change(domain.key, item.key, { ...answer, intensity })
                              }
                              label={(v) => String(v)}
                            />

                            <Text style={styles.fieldLabel}>Observed Frequency</Text>
                            <Chips
                              values={['daily', 'weekly', 'monthly'] as const}
                              chosen={answer.frequency as 'daily' | 'weekly' | 'monthly'}
                              onSelect={(frequency) =>
                                change(domain.key, item.key, { ...answer, frequency })
                              }
                              label={(v) => v.charAt(0).toUpperCase() + v.slice(1)}
                            />

                            <Input
                              label="Specific Triggers & Context (optional)"
                              value={answer.triggers ?? ''}
                              onChange={(triggers) =>
                                change(domain.key, item.key, { ...answer, triggers })
                              }
                              multiline
                            />
                          </View>
                        )}
                      </>
                    ) : (
                      <>
                        <Chips
                          values={['seeking', 'avoiding', 'typical'] as const}
                          chosen={answer && 'pattern' in answer ? answer.pattern : undefined}
                          onSelect={(pattern) =>
                            change(
                              domain.key,
                              item.key,
                              pattern === 'typical' ? { pattern } : { pattern, severity: 1 }
                            )
                          }
                          label={(v) => v.charAt(0).toUpperCase() + v.slice(1)}
                        />
                        {answer && 'pattern' in answer && answer.pattern !== 'typical' && (
                          <View style={localStyles.subQuestionBlock}>
                            <Text style={styles.fieldLabel}>Clinical Severity (1–5)</Text>
                            <Chips
                              values={[1, 2, 3, 4, 5]}
                              chosen={answer.severity}
                              onSelect={(severity) =>
                                change(domain.key, item.key, { ...answer, severity })
                              }
                              label={(v) => String(v)}
                            />
                          </View>
                        )}
                      </>
                    )}

                    {answer ? (
                      <Action
                        label="Clear Measurement"
                        secondary
                        compact
                        onPress={() => change(domain.key, item.key, null)}
                      />
                    ) : null}
                  </Panel>
                );
              })}
            </>
          ) : (
            <>
              <SectionHeading>Pre-submission Review</SectionHeading>
              <Panel style={{ padding: 16, gap: 10 }}>
                <Text style={styles.body}>
                  Total measurements captured: <Text style={{ fontWeight: '700' }}>{measured}</Text>.
                  The scoring engine computes domain averages exclusively for items you evaluated.
                  Skipped items are treated as unassessed.
                </Text>

                <View style={localStyles.summaryList}>
                  {ASSESSMENT_DOMAINS.map((d) => {
                    const completed = Object.keys(answers[d.key] ?? {}).length;
                    return (
                      <View key={d.key} style={localStyles.summaryRow}>
                        <Text style={localStyles.summaryDomainTitle}>{d.title}</Text>
                        <Tag tone={completed > 0 ? 'green' : 'neutral'}>
                          {completed} / {d.items.length}
                        </Tag>
                      </View>
                    );
                  })}
                </View>

                <Input
                  label="General Clinical Notes & Observations (optional)"
                  value={notes}
                  onChange={setNotes}
                  multiline
                  placeholder="Record contextual observations, child engagement, environmental factors..."
                />

                <Action
                  label="Submit Clinical Assessment"
                  busy={busy}
                  disabled={!measured || busy}
                  onPress={() => void submit()}
                />
              </Panel>
            </>
          )}

          <InlineError message={error} />

          <View style={localStyles.navigationRow}>
            {page > 0 ? (
              <View style={{ flex: 1 }}>
                <Action secondary label="Previous Domain" onPress={() => setPage((p) => p - 1)} />
              </View>
            ) : null}
            {page < ASSESSMENT_DOMAINS.length ? (
              <View style={{ flex: 1 }}>
                <Action label="Next Domain" onPress={() => setPage((p) => p + 1)} />
              </View>
            ) : null}
          </View>
        </>
      )}
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  progressPanel: {
    padding: 14,
    gap: 8,
    marginBottom: 8,
  },
  progressMeta: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  stepText: {
    fontFamily: typography.font,
    fontSize: 14,
    fontWeight: '700',
    color: color.ink,
  },
  itemCountText: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
  },
  progressTrack: {
    height: 6,
    borderRadius: radius.full,
    backgroundColor: color.slate100,
    overflow: 'hidden',
  },
  progressFill: {
    height: '100%',
    backgroundColor: color.primary,
    borderRadius: radius.full,
  },
  questionCard: {
    padding: 16,
    gap: 10,
    marginBottom: 8,
  },
  questionLabel: {
    fontFamily: typography.font,
    fontSize: 15,
    fontWeight: '600',
    color: color.ink,
    lineHeight: 22,
  },
  chipGroup: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 8,
    marginVertical: 4,
  },
  chip: {
    borderWidth: 1,
    borderColor: color.divider,
    backgroundColor: color.surface,
    borderRadius: radius.md,
    paddingHorizontal: 14,
    paddingVertical: 10,
    minHeight: 44,
    justifyContent: 'center',
    alignItems: 'center',
  },
  chipSelected: {
    borderColor: color.primary,
    backgroundColor: color.primaryPale,
  },
  chipText: {
    fontFamily: typography.font,
    fontSize: 13,
    fontWeight: '500',
    color: color.inkSecondary,
  },
  chipTextSelected: {
    color: color.primary,
    fontWeight: '700',
  },
  subQuestionBlock: {
    paddingLeft: 12,
    borderLeftWidth: 2,
    borderLeftColor: color.teal,
    gap: 8,
    marginVertical: 4,
  },
  summaryList: {
    marginVertical: 6,
    gap: 6,
  },
  summaryRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingVertical: 4,
    borderBottomWidth: 1,
    borderBottomColor: color.divider,
  },
  summaryDomainTitle: {
    fontFamily: typography.font,
    fontSize: 13,
    color: color.ink,
  },
  navigationRow: {
    flexDirection: 'row',
    gap: 12,
    marginTop: 8,
    marginBottom: 24,
  },
});
