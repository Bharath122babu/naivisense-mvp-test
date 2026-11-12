import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api } from '../../../src/api/session';
import { asMessage } from '../../../src/api/client';
import { parseDraftEnvelope, privateDraftPath } from '../../../src/api/privateDrafts';
import { ASSESSMENT_DOMAINS } from '../../../src/data/assessmentCatalog';
import { data } from '../../../src/data/repositories';
import { childAge, recordId, type AssessmentRecord, type Child } from '../../../src/data/domain';
import { useRemote } from '../../../src/hooks/useRemote';
import {
  buildAssessment,
  type AssessmentAnswer,
  type AssessmentAnswers,
  type AssessmentType,
} from '../../../src/api/assessmentAuthoring';
import {
  BottomSheet,
  Button,
  Card,
  ConfirmationDialog,
  EmptyState,
  FormField,
  InlineError,
  NoticeBanner,
  PageHeader,
  ProgressIndicator,
  Screen,
  SectionHeader,
  Tag,
} from '../../../src/components/Ui';
import {
  assessmentDraftKey,
  CLINICAL_SCALE_GUIDE,
  countMeasuredDomains,
  DOMAIN_SCORING_EXPLANATIONS,
  formatAssessmentTypeLabel,
  parseSavedAssessmentDraft,
  ProgressRing,
} from '../../../src/components/analytics';
import { getRiskVisual, isValidObjectId } from '../../../src/components/child/helpers';
import { useSafeBack } from '../../../src/navigation/back';
import { borders, colors, radius, space, typography, typographyStyles } from '../../../src/theme/tokens';

const CADENCE_TYPES: readonly AssessmentType[] = ['initial', 'monthly', 'quarterly'];
const SCORE_LABELS = ['Not present', 'Emerging', 'Partial', 'Independent'] as const;

type WizardStage = 'intro' | 'domains' | 'review' | 'complete';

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
            style={[localStyles.chip, isSelected && localStyles.chipSelected]}
          >
            <Text style={[localStyles.chipText, isSelected && localStyles.chipTextSelected]}>
              {label(v)}
            </Text>
          </Pressable>
        );
      })}
    </View>
  );
}

/**
 * 15-Domain Clinical Assessment Wizard (`/(app)/assessment/new`).
 * Features child-context overview, private encrypted draft recovery/save,
 * quick domain jumping via BottomSheet, explicit scoring rubrics, and
 * in-app ConfirmationDialogs (zero native Alert calls).
 */
export default function AssessmentNew() {
  const params = useLocalSearchParams<{ childId?: string | string[] }>();
  const rawChild = Array.isArray(params.childId) ? params.childId[0] : params.childId;
  const childId = typeof rawChild === 'string' ? rawChild.trim() : '';
  const validChildId = isValidObjectId(childId);

  const { state } = useAuth();
  const router = useRouter();
  const goBack = useSafeBack();
  const isTherapist = state.user?.role === 'therapist';

  const [formChild] = useState(childId);
  const [stage, setStage] = useState<WizardStage>('intro');
  const [page, setPage] = useState(0);
  const [type, setType] = useState<AssessmentType>('initial');
  const [answers, setAnswers] = useState<AssessmentAnswers>({});
  const [notes, setNotes] = useState('');
  const [dirty, setDirty] = useState(false);

  const [busy, setBusy] = useState(false);
  const [savingDraft, setSavingDraft] = useState(false);
  const [draftNotice, setDraftNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [result, setResult] = useState<AssessmentRecord | null>(null);

  const [domainPickerOpen, setDomainPickerOpen] = useState(false);
  const [confirmSubmitOpen, setConfirmSubmitOpen] = useState(false);
  const [pendingPayload, setPendingPayload] = useState<ReturnType<typeof buildAssessment> | null>(null);
  const [confirmExitOpen, setConfirmExitOpen] = useState(false);
  const [confirmDiscardDraftOpen, setConfirmDiscardDraftOpen] = useState(false);
  const [confirmResumeDraftOpen, setConfirmResumeDraftOpen] = useState(false);

  const childRecord = useRemote<Child | null>(
    () => (isTherapist && validChildId ? data.children.one(childId) : Promise.resolve(null)),
    [isTherapist, validChildId, childId]
  );

  const draftPath = useMemo(() => {
    if (!validChildId) return null;
    try {
      return privateDraftPath(assessmentDraftKey(childId, type));
    } catch {
      return null;
    }
  }, [validChildId, childId, type]);

  const serverDraft = useRemote(
    () => (isTherapist && draftPath ? api.get<unknown>(draftPath) : Promise.resolve(null)),
    [isTherapist, draftPath]
  );

  const parsedServerDraft = useMemo(() => {
    if (!serverDraft.data) return null;
    try {
      const env = parseDraftEnvelope(serverDraft.data);
      if (!env.content) return null;
      return {
        updatedAt: env.updated_at,
        restored: parseSavedAssessmentDraft(env.content),
      };
    } catch {
      return null;
    }
  }, [serverDraft.data]);

  const [draftEditVersion, setDraftEditVersion] = useState<string | undefined>(undefined);
  useEffect(() => {
    if (serverDraft.data) {
      try {
        const env = parseDraftEnvelope(serverDraft.data);
        setDraftEditVersion(env.updated_at);
      } catch {
        setDraftEditVersion(undefined);
      }
    } else {
      setDraftEditVersion(undefined);
    }
  }, [serverDraft.data]);

  const measured = useMemo(
    () => Object.values(answers).reduce((sum, rows) => sum + Object.keys(rows).length, 0),
    [answers]
  );

  const change = useCallback((domainKey: string, key: string, value: AssessmentAnswer | null) => {
    setAnswers((prev) => {
      const section = { ...prev[domainKey] };
      if (value === null) delete section[key];
      else section[key] = value;
      return { ...prev, [domainKey]: section };
    });
    setDirty(true);
    setError(null);
    setDraftNotice(null);
  }, []);

  const handleSaveDraft = useCallback(async () => {
    if (!draftPath || savingDraft || busy) return;
    setSavingDraft(true);
    setError(null);
    setDraftNotice(null);
    try {
      await api.put(draftPath, {
        content: {
          version: 1,
          page: stage === 'review' ? ASSESSMENT_DOMAINS.length : page,
          type,
          answers,
          notes,
        },
        ...(draftEditVersion ? { expected_edit_version: draftEditVersion } : {}),
      });
      await serverDraft.reload();
      setDirty(false);
      setDraftNotice('Encrypted draft saved privately on your centre server.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setSavingDraft(false);
    }
  }, [draftPath, savingDraft, busy, stage, page, type, answers, notes, draftEditVersion, serverDraft]);

  const handleConfirmResumeDraft = useCallback(() => {
    if (!parsedServerDraft) {
      setConfirmResumeDraftOpen(false);
      return;
    }
    const { restored } = parsedServerDraft;
    setType(restored.type);
    setAnswers(restored.answers);
    setNotes(restored.notes);
    if (restored.page >= ASSESSMENT_DOMAINS.length) {
      setStage('review');
    } else {
      setPage(restored.page);
      setStage('domains');
    }
    setDirty(false);
    setConfirmResumeDraftOpen(false);
    setDraftNotice('Saved assessment draft restored.');
  }, [parsedServerDraft]);

  const handleConfirmDiscardDraft = useCallback(async () => {
    if (!draftPath) return;
    setSavingDraft(true);
    try {
      await api.delete(draftPath);
      await serverDraft.reload();
      setConfirmDiscardDraftOpen(false);
      setDraftNotice('Saved server draft discarded.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setSavingDraft(false);
    }
  }, [draftPath, serverDraft]);

  const prepareSubmit = useCallback(() => {
    setError(null);
    try {
      const payload = buildAssessment(childId, type, answers, notes);
      setPendingPayload(payload);
      setConfirmSubmitOpen(true);
    } catch (e) {
      setError(asMessage(e));
    }
  }, [childId, type, answers, notes]);

  const executeSubmit = useCallback(async () => {
    if (!pendingPayload || busy || stage === 'complete') return;
    setBusy(true);
    setError(null);
    try {
      const created = await api.post<AssessmentRecord>('/assessments', pendingPayload);
      if (draftPath) {
        await api.delete(draftPath).catch(() => undefined);
      }
      setConfirmSubmitOpen(false);
      setPendingPayload(null);
      setDirty(false);
      setResult(created);
      setStage('complete');
    } catch (e) {
      setConfirmSubmitOpen(false);
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }, [pendingPayload, busy, stage, draftPath]);

  const handleHeaderBack = useCallback(() => {
    if (stage === 'complete') {
      router.replace({ pathname: '/(app)/child/[id]', params: { id: childId } });
      return;
    }
    if (stage === 'review') {
      setPage(ASSESSMENT_DOMAINS.length - 1);
      setStage('domains');
      return;
    }
    if (stage === 'domains') {
      if (page > 0) {
        setPage((p) => p - 1);
      } else {
        setStage('intro');
      }
      return;
    }
    if (dirty && measured > 0) {
      setConfirmExitOpen(true);
      return;
    }
    goBack();
  }, [stage, page, dirty, measured, router, childId, goBack]);

  if (!isTherapist) {
    return (
      <Screen>
        <PageHeader title="Access Restricted" subtitle="Clinical Authoring" onBack={goBack} />
        <EmptyState
          icon="shield"
          title="Therapist Access Required"
          detail="Only assigned therapists may conduct and submit 15-domain developmental assessments."
        />
      </Screen>
    );
  }

  if (!validChildId || childId !== formChild) {
    return (
      <Screen>
        <PageHeader title="Assessment Wizard" subtitle="Invalid Child Scope" onBack={goBack} />
        <EmptyState
          icon="alert-circle"
          title="Select a Valid Child Profile"
          detail="Please launch the assessment wizard directly from an active child record."
        />
      </Screen>
    );
  }

  const domain = stage === 'domains' ? ASSESSMENT_DOMAINS[page] : undefined;
  const age = childRecord.data ? childAge(childRecord.data) : null;
  const createdId = result ? recordId(result) : '';

  const stepHeaderSub =
    stage === 'intro'
      ? 'Overview & Cadence'
      : stage === 'domains' && domain
        ? `Domain ${page + 1} of ${ASSESSMENT_DOMAINS.length}`
        : stage === 'review'
          ? 'Clinical Review'
          : 'Completed';

  return (
    <Screen>
      <PageHeader
        title={childRecord.data?.name ? `Assessment · ${childRecord.data.name}` : 'Developmental Assessment'}
        subtitle={stepHeaderSub}
        onBack={handleHeaderBack}
        rightAction={
          stage === 'domains' || stage === 'review' ? (
            <Button
              label="Domains"
              variant="outline"
              size="small"
              fullWidth={false}
              onPress={() => setDomainPickerOpen(true)}
            />
          ) : undefined
        }
      />

      {stage === 'complete' && result ? (
        <View style={localStyles.stageStack}>
          <Card variant="clinical" style={localStyles.resultCard}>
            <View style={localStyles.resultHero}>
              <ProgressRing
                percentage={
                  typeof result.overall_score_pct === 'number'
                    ? Math.round(result.overall_score_pct)
                    : null
                }
                label="Composite"
                caption={formatAssessmentTypeLabel(result.type)}
                tone={
                  result.risk_level === 'green'
                    ? 'teal'
                    : result.risk_level === 'red'
                      ? 'red'
                      : 'amber'
                }
                size={94}
              />
              <View style={localStyles.resultInfo}>
                <View style={localStyles.badgeRow}>
                  <Tag tone="teal" size="compact">
                    Saved to Chart
                  </Tag>
                  <Tag tone={getRiskVisual(result.risk_level).tone} size="compact">
                    {getRiskVisual(result.risk_level).label}
                  </Tag>
                </View>
                <Text style={localStyles.resultTitle}>Evaluation Recorded</Text>
                <Text style={localStyles.resultSub}>
                  {countMeasuredDomains(result)} of {ASSESSMENT_DOMAINS.length} developmental domains evaluated ({measured} items recorded).
                </Text>
              </View>
            </View>

            <NoticeBanner
              tone="info"
              title="Scoring Interpretation"
              message={CLINICAL_SCALE_GUIDE.proxyDqNote}
            />
          </Card>

          <View style={localStyles.actionStack}>
            {createdId ? (
              <Button
                label="View Assessment Analytics"
                variant="primary"
                leadingIcon="file-text"
                onPress={() =>
                  router.replace({ pathname: '/(app)/assessment/[id]', params: { id: createdId } })
                }
              />
            ) : null}
            <Button
              label="Return to Child Profile"
              variant="secondary"
              onPress={() =>
                router.replace({ pathname: '/(app)/child/[id]', params: { id: childId } })
              }
            />
          </View>
        </View>
      ) : (
        <View style={localStyles.stageStack}>
          {/* Intro Stage */}
          {stage === 'intro' ? (
            <>
              <Card variant="clinical" style={localStyles.introCard}>
                <Text style={localStyles.introEyebrow}>Clinical Evaluation Context</Text>
                <Text style={localStyles.introTitle}>
                  {childRecord.data?.name || 'Pediatric Evaluation'}
                </Text>
                <Text style={localStyles.introMeta}>
                  {age !== null ? `Age ${age} years · ` : ''}
                  {ASSESSMENT_DOMAINS.length} Standardized Developmental Domains
                </Text>
                <Text style={localStyles.introDesc}>
                  Evaluate only observed or caregiver-verified skills. Skipped items remain intentionally unmeasured and never count as 0%.
                </Text>
              </Card>

              <Card variant="standard" style={localStyles.cardBlock}>
                <SectionHeader title="Evaluation Classification" />
                <Chips
                  values={CADENCE_TYPES}
                  chosen={type}
                  onSelect={(nextType) => {
                    setType(nextType);
                    setDraftNotice(null);
                  }}
                  label={(v) => formatAssessmentTypeLabel(v)}
                />
                <Text style={localStyles.cadenceHint}>
                  Select whether this evaluation is an Initial baseline, Monthly check-in, or Quarterly milestone review.
                </Text>
              </Card>

              {parsedServerDraft ? (
                <Card variant="information" style={localStyles.cardBlock}>
                  <NoticeBanner
                    tone="info"
                    title="Private Unfinished Draft Found"
                    message={`A saved ${formatAssessmentTypeLabel(parsedServerDraft.restored.type)} draft (${Object.values(parsedServerDraft.restored.answers).reduce((n, r) => n + Object.keys(r).length, 0)} items measured) is available on this centre server.`}
                  />
                  <View style={localStyles.draftActionsRow}>
                    <View style={{ flex: 1 }}>
                      <Button
                        label="Resume Saved Draft"
                        variant="secondary"
                        size="small"
                        onPress={() => setConfirmResumeDraftOpen(true)}
                      />
                    </View>
                    <View style={{ flex: 1 }}>
                      <Button
                        label="Discard Draft"
                        variant="outline"
                        size="small"
                        onPress={() => setConfirmDiscardDraftOpen(true)}
                      />
                    </View>
                  </View>
                </Card>
              ) : null}

              <Card variant="standard" style={localStyles.cardBlock}>
                <SectionHeader title="Domain Scoring Reference" />
                <View style={localStyles.rubricList}>
                  {(['standard', 'behavioral', 'sensory'] as const).map((kind) => {
                    const info = DOMAIN_SCORING_EXPLANATIONS[kind];
                    return (
                      <View key={kind} style={localStyles.rubricItem}>
                        <Text style={localStyles.rubricTitle}>{info.badge}</Text>
                        <Text style={localStyles.rubricDesc}>{info.scaleLabel}</Text>
                      </View>
                    );
                  })}
                </View>
              </Card>

              <InlineError message={error} />

              <View style={localStyles.actionStack}>
                <Button
                  label="Begin 15-Domain Evaluation"
                  variant="primary"
                  trailingIcon="chevron-right"
                  onPress={() => {
                    setPage(0);
                    setStage('domains');
                  }}
                />
                <Button
                  label="Jump to Specific Domain"
                  variant="outline"
                  onPress={() => setDomainPickerOpen(true)}
                />
              </View>
            </>
          ) : null}

          {/* Domain / Review Progress Strip */}
          {stage === 'domains' || stage === 'review' ? (
            <Card variant="standard" style={localStyles.progressCard}>
              <View style={localStyles.progressTop}>
                <View style={{ flex: 1, minWidth: 0 }}>
                  <Text style={localStyles.progressTitle} numberOfLines={1}>
                    {stage === 'review'
                      ? 'Final Pre-Submission Review'
                      : domain?.title ?? 'Assessment Domain'}
                  </Text>
                  <Text style={localStyles.progressSub}>
                    {measured} items recorded · {formatAssessmentTypeLabel(type)}
                  </Text>
                </View>
                <Button
                  label={savingDraft ? 'Saving...' : 'Save Draft'}
                  variant="outline"
                  size="small"
                  fullWidth={false}
                  loading={savingDraft}
                  onPress={() => void handleSaveDraft()}
                />
              </View>

              <ProgressIndicator
                value={
                  stage === 'review'
                    ? 100
                    : Math.round(((page + 1) / (ASSESSMENT_DOMAINS.length + 1)) * 100)
                }
                showPercentage={false}
                tone="primary"
              />

              {draftNotice ? (
                <Text style={localStyles.draftSavedText}>{draftNotice}</Text>
              ) : null}
            </Card>
          ) : null}

          {/* Active Domain Question List */}
          {stage === 'domains' && domain ? (
            <>
              <View style={localStyles.domainIntroRow}>
                <SectionHeader title={domain.title} count={domain.items.length} />
                <Tag tone="blue" size="compact">
                  {DOMAIN_SCORING_EXPLANATIONS[domain.type].badge}
                </Tag>
              </View>

              {domain.items.map((item) => {
                const answer = answers[domain.key]?.[item.key];
                return (
                  <Card key={item.key} variant="standard" style={localStyles.questionCard}>
                    <Text style={localStyles.questionLabel}>{item.label}</Text>

                    {domain.type === 'standard' ? (
                      <Chips
                        values={[0, 1, 2, 3]}
                        chosen={
                          answer && 'score' in answer ? (answer as { score: number }).score : undefined
                        }
                        onSelect={(score) => change(domain.key, item.key, { score })}
                        label={(v) => `${v} · ${SCORE_LABELS[v]}`}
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
                        {answer && 'present' in answer && answer.present ? (
                          <View style={localStyles.subQuestionBlock}>
                            <Text style={localStyles.subLabel}>Intensity (0–5)</Text>
                            <Chips
                              values={[0, 1, 2, 3, 4, 5]}
                              chosen={answer.intensity}
                              onSelect={(intensity) =>
                                change(domain.key, item.key, { ...answer, intensity })
                              }
                              label={(v) => String(v)}
                            />

                            <Text style={localStyles.subLabel}>Observed Frequency</Text>
                            <Chips
                              values={['daily', 'weekly', 'monthly'] as const}
                              chosen={answer.frequency as 'daily' | 'weekly' | 'monthly'}
                              onSelect={(frequency) =>
                                change(domain.key, item.key, { ...answer, frequency })
                              }
                              label={(v) => v.charAt(0).toUpperCase() + v.slice(1)}
                            />

                            <FormField
                              label="Triggers & Context (optional)"
                              value={answer.triggers ?? ''}
                              onChangeText={(triggers) =>
                                change(domain.key, item.key, { ...answer, triggers })
                              }
                              multiline
                              placeholder="Auditory transitions, fatigue, task demand..."
                            />
                          </View>
                        ) : null}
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
                        {answer && 'pattern' in answer && answer.pattern !== 'typical' ? (
                          <View style={localStyles.subQuestionBlock}>
                            <Text style={localStyles.subLabel}>Clinical Severity (1–5)</Text>
                            <Chips
                              values={[1, 2, 3, 4, 5]}
                              chosen={answer.severity}
                              onSelect={(severity) =>
                                change(domain.key, item.key, { ...answer, severity })
                              }
                              label={(v) => String(v)}
                            />
                          </View>
                        ) : null}
                      </>
                    )}

                    {answer ? (
                      <View style={localStyles.clearWrap}>
                        <Button
                          label="Clear Measurement"
                          variant="ghost"
                          size="small"
                          fullWidth={false}
                          onPress={() => change(domain.key, item.key, null)}
                        />
                      </View>
                    ) : null}
                  </Card>
                );
              })}
            </>
          ) : null}

          {/* Final Pre-Submission Review */}
          {stage === 'review' ? (
            <Card variant="standard" style={localStyles.cardBlock}>
              <SectionHeader title="Pre-Submission Domain Summary" />
              <Text style={localStyles.reviewLead}>
                {measured} clinical item{measured === 1 ? '' : 's'} evaluated. Unevaluated items remain unmeasured and are excluded from domain averages.
              </Text>

              <View style={localStyles.summaryList}>
                {ASSESSMENT_DOMAINS.map((d, idx) => {
                  const completed = Object.keys(answers[d.key] ?? {}).length;
                  return (
                    <Pressable
                      key={d.key}
                      accessibilityRole="button"
                      onPress={() => {
                        setPage(idx);
                        setStage('domains');
                      }}
                      style={localStyles.summaryRow}
                    >
                      <Text style={localStyles.summaryDomainTitle} numberOfLines={1}>
                        {d.title}
                      </Text>
                      <Tag tone={completed > 0 ? 'teal' : 'neutral'} size="compact">
                        {completed} / {d.items.length}
                      </Tag>
                    </Pressable>
                  );
                })}
              </View>

              <FormField
                label="General Clinical Notes & Observations (optional)"
                value={notes}
                onChangeText={(txt) => {
                  setNotes(txt);
                  setDirty(true);
                }}
                multiline
                placeholder="Child engagement, regulatory state, contextual observations..."
              />

              <Button
                label="Submit Clinical Assessment"
                variant="primary"
                loading={busy}
                disabled={measured === 0 || busy}
                onPress={prepareSubmit}
              />
            </Card>
          ) : null}

          <InlineError message={error} />

          {/* Bottom Step Controls */}
          {stage === 'domains' || stage === 'review' ? (
            <View style={localStyles.navigationRow}>
              <View style={{ flex: 1 }}>
                <Button
                  variant="outline"
                  label={
                    stage === 'review'
                      ? 'Back to Domains'
                      : page === 0
                        ? 'Back to Intro'
                        : 'Previous'
                  }
                  onPress={handleHeaderBack}
                />
              </View>
              {stage === 'domains' ? (
                <View style={{ flex: 1 }}>
                  <Button
                    variant="primary"
                    label={
                      page === ASSESSMENT_DOMAINS.length - 1 ? 'Review & Submit' : 'Next Domain'
                    }
                    onPress={() => {
                      if (page < ASSESSMENT_DOMAINS.length - 1) setPage((p) => p + 1);
                      else setStage('review');
                    }}
                  />
                </View>
              ) : null}
            </View>
          ) : null}
        </View>
      )}

      {/* Domain Quick-Jump Drawer */}
      <BottomSheet
        visible={domainPickerOpen}
        onClose={() => setDomainPickerOpen(false)}
        title="Jump to Domain"
        subtitle={`${measured} items measured across ${ASSESSMENT_DOMAINS.length} domains`}
      >
        <View style={localStyles.pickerList}>
          {ASSESSMENT_DOMAINS.map((d, idx) => {
            const count = Object.keys(answers[d.key] ?? {}).length;
            const active = stage === 'domains' && page === idx;
            return (
              <Pressable
                key={d.key}
                accessibilityRole="button"
                onPress={() => {
                  setPage(idx);
                  setStage('domains');
                  setDomainPickerOpen(false);
                }}
                style={[localStyles.pickerRow, active && localStyles.pickerRowActive]}
              >
                <View style={{ flex: 1, minWidth: 0 }}>
                  <Text style={localStyles.pickerTitle}>
                    {idx + 1}. {d.title}
                  </Text>
                  <Text style={localStyles.pickerSub}>
                    {DOMAIN_SCORING_EXPLANATIONS[d.type].badge}
                  </Text>
                </View>
                <Tag tone={count > 0 ? 'teal' : 'neutral'} size="compact">
                  {count}/{d.items.length}
                </Tag>
              </Pressable>
            );
          })}
          <Button
            label="Go to Final Review & Submit"
            variant="secondary"
            onPress={() => {
              setStage('review');
              setDomainPickerOpen(false);
            }}
          />
        </View>
      </BottomSheet>

      {/* Final Submission Confirmation */}
      <ConfirmationDialog
        visible={confirmSubmitOpen}
        title="Submit Clinical Assessment?"
        message="The server will compute normalized domain scores and record this evaluation on the child's chart. Confirm all measured ratings reflect observed skills."
        confirmLabel="Submit Assessment"
        cancelLabel="Review Again"
        loading={busy}
        onConfirm={() => void executeSubmit()}
        onCancel={() => {
          setConfirmSubmitOpen(false);
          setPendingPayload(null);
        }}
      />

      {/* Unsaved Exit Confirmation */}
      <ConfirmationDialog
        visible={confirmExitOpen}
        title="Leave Unsaved Evaluation?"
        message="You have unsaved clinical measurements. Save a private server draft before leaving or discard changes?"
        confirmLabel="Leave Without Saving"
        cancelLabel="Stay in Wizard"
        destructive
        onConfirm={() => {
          setConfirmExitOpen(false);
          goBack();
        }}
        onCancel={() => setConfirmExitOpen(false)}
      />

      {/* Resume Draft Confirmation */}
      <ConfirmationDialog
        visible={confirmResumeDraftOpen}
        title="Restore Saved Assessment Draft?"
        message="Restoring your encrypted server draft replaces any current answers selected in this wizard."
        confirmLabel="Restore Draft"
        cancelLabel="Cancel"
        onConfirm={handleConfirmResumeDraft}
        onCancel={() => setConfirmResumeDraftOpen(false)}
      />

      {/* Discard Draft Confirmation */}
      <ConfirmationDialog
        visible={confirmDiscardDraftOpen}
        title="Discard Private Server Draft?"
        message="This permanently removes the unfinished evaluation draft stored for your therapist account."
        confirmLabel="Discard Draft"
        cancelLabel="Keep Draft"
        destructive
        loading={savingDraft}
        onConfirm={() => void handleConfirmDiscardDraft()}
        onCancel={() => setConfirmDiscardDraftOpen(false)}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  stageStack: {
    gap: space.md,
    paddingBottom: space.xl,
  },
  introCard: {
    gap: space.xs,
  },
  introEyebrow: {
    ...typographyStyles.label,
    fontSize: typography.size.tiny,
    color: colors.accent,
    textTransform: 'uppercase',
  },
  introTitle: {
    ...typographyStyles.pageTitle,
    color: colors.primary,
  },
  introMeta: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
  },
  introDesc: {
    ...typographyStyles.body,
    color: colors.textSecondary,
    marginTop: 2,
  },
  cardBlock: {
    gap: space.sm,
  },
  cadenceHint: {
    ...typographyStyles.caption,
    color: colors.textMuted,
  },
  draftActionsRow: {
    flexDirection: 'row',
    gap: space.sm,
    marginTop: space.xs,
  },
  rubricList: {
    gap: space.xs,
  },
  rubricItem: {
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.sm,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    padding: space.sm,
    gap: 2,
  },
  rubricTitle: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.primary,
  },
  rubricDesc: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  actionStack: {
    gap: space.sm,
  },
  progressCard: {
    gap: space.xs,
  },
  progressTop: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.sm,
  },
  progressTitle: {
    ...typographyStyles.cardTitle,
  },
  progressSub: {
    ...typographyStyles.caption,
    color: colors.textMuted,
  },
  draftSavedText: {
    ...typographyStyles.caption,
    color: colors.accent,
    marginTop: 2,
  },
  domainIntroRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.sm,
  },
  questionCard: {
    gap: space.xs,
  },
  questionLabel: {
    ...typographyStyles.cardTitle,
  },
  chipGroup: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginVertical: space.xxs,
  },
  chip: {
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surface,
    borderRadius: radius.md,
    paddingHorizontal: space.md,
    paddingVertical: space.xs,
    minHeight: 42,
    justifyContent: 'center',
    alignItems: 'center',
  },
  chipSelected: {
    borderColor: colors.primary,
    backgroundColor: colors.primaryPale,
  },
  chipText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  chipTextSelected: {
    color: colors.primary,
    fontWeight: typography.weight.bold,
  },
  subQuestionBlock: {
    paddingLeft: space.sm,
    borderLeftWidth: 2,
    borderLeftColor: colors.accent,
    gap: space.xs,
    marginVertical: space.xxs,
  },
  subLabel: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
  },
  clearWrap: {
    alignSelf: 'flex-start',
  },
  reviewLead: {
    ...typographyStyles.body,
    color: colors.textSecondary,
  },
  summaryList: {
    gap: 6,
  },
  summaryRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    gap: space.sm,
    paddingVertical: space.xs,
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
  },
  summaryDomainTitle: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
    color: colors.textPrimary,
    flex: 1,
  },
  navigationRow: {
    flexDirection: 'row',
    gap: space.sm,
  },
  resultCard: {
    gap: space.md,
  },
  resultHero: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'center',
    gap: space.md,
  },
  resultInfo: {
    flex: 1,
    minWidth: 190,
    gap: space.xs,
  },
  badgeRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  resultTitle: {
    ...typographyStyles.pageTitle,
    color: colors.primary,
  },
  resultSub: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  pickerList: {
    gap: space.xs,
  },
  pickerRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.sm,
    paddingHorizontal: space.sm,
    paddingVertical: space.sm,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    backgroundColor: colors.surface,
  },
  pickerRowActive: {
    borderColor: colors.primary,
    backgroundColor: colors.primaryPale,
  },
  pickerTitle: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
  },
  pickerSub: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textMuted,
  },
});
