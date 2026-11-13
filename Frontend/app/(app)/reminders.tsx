import React, { useState, useEffect, useCallback, useMemo } from 'react';
import {
  View,
  Text,
  ScrollView,
  Pressable,
  RefreshControl,
  StyleSheet,
  Switch,
  TextInput,
  useWindowDimensions,
} from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import { useSafeBack } from '../../src/navigation/back';
import { data } from '../../src/data/repositories';
import { asMessage } from '../../src/api/client';
import {
  type NotificationPreferenceItem,
  type SmartReminderItem,
  type EscalationEventItem,
  type EscalationPolicyItem,
} from '../../src/data/domain';
import {
  AppHeader,
  BottomSheet,
  Button,
  Card,
  Divider,
  Empty,
  InlineError,
  LoadingIndicator,
  NoticeBanner,
  Screen,
  StatusBadge,
  Tag,
} from '../../src/components/Ui';
import { Icon, type IconName } from '../../src/components/Icons';
import {
  colors,
  space,
  radius,
  typographyStyles,
} from '../../src/theme/tokens';

type ActiveTab = 'preferences' | 'reminders' | 'escalations' | 'policies';

const CATEGORY_ICONS: Record<string, IconName> = {
  appointment: 'calendar',
  home_activity: 'activity',
  documentation: 'file-text',
  clinical_review: 'shield',
  diet: 'diet',
  general: 'bell',
};

export default function RemindersScreen() {
  const { state } = useAuth();
  const user = state.user;
  const userRole = user?.role || 'parent';
  const isStaff = userRole !== 'parent';
  const isSupervisor = ['lead_therapist', 'center_head', 'platform_admin'].includes(userRole);
  const goBack = useSafeBack('/(app)/more');
  const { width } = useWindowDimensions();
  const isWide = width >= 768;

  // Tabs
  const [activeTab, setActiveTab] = useState<ActiveTab>('preferences');

  // State
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [successMsg, setSuccessMsg] = useState<string | null>(null);

  // Data
  const [preferences, setPreferences] = useState<NotificationPreferenceItem | null>(null);
  const [reminders, setReminders] = useState<SmartReminderItem[]>([]);
  const [escalations, setEscalations] = useState<EscalationEventItem[]>([]);
  const [policies, setPolicies] = useState<EscalationPolicyItem[]>([]);

  // Category filter for reminders
  const [reminderFilter, setReminderFilter] = useState<string>('all');

  // Modals & Action Dialogs
  const [rescheduleReminderTarget, setRescheduleReminderTarget] = useState<SmartReminderItem | null>(null);
  const [newScheduleTime, setNewScheduleTime] = useState<string>('');

  const [acknowledgeTarget, setAcknowledgeTarget] = useState<EscalationEventItem | null>(null);
  const [ackNotes, setAckNotes] = useState<string>('');

  const [resolveTarget, setResolveTarget] = useState<EscalationEventItem | null>(null);
  const [resolveNotes, setResolveNotes] = useState<string>('');

  const [editingPolicy, setEditingPolicy] = useState<EscalationPolicyItem | null>(null);
  const [policyThresholdInput, setPolicyThresholdInput] = useState<string>('');

  // Preference edit copy
  const [prefDraft, setPrefDraft] = useState<Partial<NotificationPreferenceItem>>({});
  const [savingPrefs, setSavingPrefs] = useState(false);

  const loadData = useCallback(async () => {
    try {
      setError(null);
      const prefData = await data.reminders.preferences();
      setPreferences(prefData);
      setPrefDraft(prefData);

      const remData = await data.reminders.list();
      setReminders(remData || []);

      if (isStaff) {
        const [escData, polData] = await Promise.all([
          data.reminders.escalations(),
          data.reminders.policies(),
        ]);
        setEscalations(escData || []);
        setPolicies(polData || []);
      }
    } catch (err) {
      setError(asMessage(err));
    } finally {
      setLoading(false);
      setRefreshing(false);
    }
  }, [isStaff]);

  useEffect(() => {
    loadData();
  }, [loadData]);

  const onRefresh = useCallback(() => {
    setRefreshing(true);
    loadData();
  }, [loadData]);

  // Handle Preference Toggle
  const handleTogglePref = (key: keyof NotificationPreferenceItem, val: boolean) => {
    setPrefDraft((prev) => ({ ...prev, [key]: val }));
  };

  const handleSavePreferences = async () => {
    try {
      setSavingPrefs(true);
      setError(null);
      setSuccessMsg(null);
      const updated = await data.reminders.updatePreferences(prefDraft);
      setPreferences(updated);
      setPrefDraft(updated);
      setSuccessMsg('Notification preferences updated successfully.');
    } catch (err) {
      setError(asMessage(err));
    } finally {
      setSavingPrefs(false);
    }
  };

  // Reminder Reschedule
  const handleRescheduleSubmit = async () => {
    if (!rescheduleReminderTarget || !newScheduleTime) return;
    try {
      setError(null);
      await data.reminders.reschedule(rescheduleReminderTarget.id, newScheduleTime);
      setRescheduleReminderTarget(null);
      setNewScheduleTime('');
      setSuccessMsg('Reminder rescheduled successfully.');
      loadData();
    } catch (err) {
      setError(asMessage(err));
    }
  };

  // Reminder Cancel
  const handleCancelReminder = async (rem: SmartReminderItem) => {
    try {
      setError(null);
      await data.reminders.cancel(rem.id);
      setSuccessMsg('Reminder cancelled.');
      loadData();
    } catch (err) {
      setError(asMessage(err));
    }
  };

  // Escalation Acknowledge
  const handleAcknowledgeSubmit = async () => {
    if (!acknowledgeTarget) return;
    try {
      setError(null);
      await data.reminders.acknowledgeEscalation(acknowledgeTarget.id, ackNotes || undefined);
      setAcknowledgeTarget(null);
      setAckNotes('');
      setSuccessMsg('Escalation acknowledged.');
      loadData();
    } catch (err) {
      setError(asMessage(err));
    }
  };

  // Escalation Resolve
  const handleResolveSubmit = async () => {
    if (!resolveTarget || !resolveNotes.trim()) return;
    try {
      setError(null);
      await data.reminders.resolveEscalation(resolveTarget.id, resolveNotes.trim());
      setResolveTarget(null);
      setResolveNotes('');
      setSuccessMsg('Escalation resolved with clinical notes.');
      loadData();
    } catch (err) {
      setError(asMessage(err));
    }
  };

  // Policy Threshold Save
  const handlePolicySave = async () => {
    if (!editingPolicy) return;
    const hours = parseInt(policyThresholdInput, 10);
    if (isNaN(hours) || hours < 1) {
      setError('Threshold hours must be a positive integer.');
      return;
    }
    try {
      setError(null);
      await data.reminders.updatePolicy(editingPolicy.policy_type, hours, editingPolicy.business_hours_only);
      setEditingPolicy(null);
      setPolicyThresholdInput('');
      setSuccessMsg(`SLA threshold updated for ${editingPolicy.policy_type}.`);
      loadData();
    } catch (err) {
      setError(asMessage(err));
    }
  };

  const filteredReminders = useMemo(() => {
    if (reminderFilter === 'all') return reminders;
    return reminders.filter((r) => r.category === reminderFilter);
  }, [reminders, reminderFilter]);

  const activeEscalationsCount = useMemo(() => {
    return escalations.filter((e) => e.status === 'active' || e.status === 'acknowledged').length;
  }, [escalations]);

  if (loading && !refreshing) {
    return (
      <Screen style={styles.loadingContainer}>
        <LoadingIndicator message="Loading reminders & escalation policies..." />
      </Screen>
    );
  }

  return (
    <Screen style={styles.container}>
      <AppHeader
        title="Reminders & Escalations"
        subtitle={isStaff ? 'Smart clinical notifications, SLA queues & preferences' : 'Personal notification & care reminder preferences'}
        onBack={goBack}
      />

      {error ? (
        <View style={styles.bannerWrap}>
          <InlineError message={error} />
        </View>
      ) : null}

      {successMsg ? (
        <View style={styles.bannerWrap}>
          <NoticeBanner
            tone="teal"
            title="Success"
            message={successMsg}
          />
        </View>
      ) : null}

      {/* Segmented Tab Navigation */}
      <View style={styles.tabBar}>
        <Pressable
          style={[styles.tabItem, activeTab === 'preferences' && styles.tabItemActive]}
          onPress={() => setActiveTab('preferences')}
        >
          <Icon name="bell" size={16} color={activeTab === 'preferences' ? colors.primary : colors.textSecondary} />
          <Text style={[styles.tabLabel, activeTab === 'preferences' && styles.tabLabelActive]}>
            Preferences
          </Text>
        </Pressable>

        <Pressable
          style={[styles.tabItem, activeTab === 'reminders' && styles.tabItemActive]}
          onPress={() => setActiveTab('reminders')}
        >
          <Icon name="calendar" size={16} color={activeTab === 'reminders' ? colors.primary : colors.textSecondary} />
          <Text style={[styles.tabLabel, activeTab === 'reminders' && styles.tabLabelActive]}>
            Reminders ({reminders.length})
          </Text>
        </Pressable>

        {isStaff && (
          <Pressable
            style={[styles.tabItem, activeTab === 'escalations' && styles.tabItemActive]}
            onPress={() => setActiveTab('escalations')}
          >
            <Icon name="alert-circle" size={16} color={activeTab === 'escalations' ? colors.primary : colors.textSecondary} />
            <Text style={[styles.tabLabel, activeTab === 'escalations' && styles.tabLabelActive]}>
              Escalations {activeEscalationsCount > 0 ? `(${activeEscalationsCount})` : ''}
            </Text>
          </Pressable>
        )}

        {isSupervisor && (
          <Pressable
            style={[styles.tabItem, activeTab === 'policies' && styles.tabItemActive]}
            onPress={() => setActiveTab('policies')}
          >
            <Icon name="shield" size={16} color={activeTab === 'policies' ? colors.primary : colors.textSecondary} />
            <Text style={[styles.tabLabel, activeTab === 'policies' && styles.tabLabelActive]}>
              SLA Policies
            </Text>
          </Pressable>
        )}
      </View>

      <ScrollView
        contentContainerStyle={[styles.scrollContent, isWide && styles.wideContent]}
        refreshControl={<RefreshControl refreshing={refreshing} onRefresh={onRefresh} colors={[colors.primary]} />}
      >
        {/* ================= TAB 1: PREFERENCES ================= */}
        {activeTab === 'preferences' && (
          <View style={styles.sectionWrap}>
            {/* Category Preferences */}
            <Card style={styles.cardSection}>
              <View style={styles.cardHeader}>
                <Icon name="bell" size={20} color={colors.primary} />
                <Text style={styles.cardTitle}>Reminder Categories</Text>
              </View>
              <Text style={styles.cardSubtitle}>
                Choose which types of reminders and updates you wish to receive.
              </Text>
              <Divider />

              <View style={styles.toggleRow}>
                <View style={styles.toggleInfo}>
                  <Text style={styles.toggleTitle}>Therapy Appointments</Text>
                  <Text style={styles.toggleDesc}>24-hour and 1-hour session alerts, cancellations, and reschedules.</Text>
                </View>
                <Switch
                  value={prefDraft.appointment_reminders ?? true}
                  onValueChange={(v) => handleTogglePref('appointment_reminders', v)}
                  trackColor={{ false: colors.border, true: colors.primary }}
                />
              </View>
              <Divider />

              <View style={styles.toggleRow}>
                <View style={styles.toggleInfo}>
                  <Text style={styles.toggleTitle}>Home Activities & Routines</Text>
                  <Text style={styles.toggleDesc}>Daily activity prompts and pending home task reminders.</Text>
                </View>
                <Switch
                  value={prefDraft.home_activity_reminders ?? true}
                  onValueChange={(v) => handleTogglePref('home_activity_reminders', v)}
                  trackColor={{ false: colors.border, true: colors.primary }}
                />
              </View>
              <Divider />

              <View style={styles.toggleRow}>
                <View style={styles.toggleInfo}>
                  <Text style={styles.toggleTitle}>Clinical Documentation</Text>
                  <Text style={styles.toggleDesc}>Pending session notes, note approval alerts, and follow-ups.</Text>
                </View>
                <Switch
                  value={prefDraft.documentation_reminders ?? true}
                  onValueChange={(v) => handleTogglePref('documentation_reminders', v)}
                  trackColor={{ false: colors.border, true: colors.primary }}
                />
              </View>
              <Divider />

              <View style={styles.toggleRow}>
                <View style={styles.toggleInfo}>
                  <Text style={styles.toggleTitle}>Clinical Reviews & Concerns</Text>
                  <Text style={styles.toggleDesc}>New clinical concerns, progress review draft releases, and signs-off.</Text>
                </View>
                <Switch
                  value={prefDraft.clinical_review_reminders ?? true}
                  onValueChange={(v) => handleTogglePref('clinical_review_reminders', v)}
                  trackColor={{ false: colors.border, true: colors.primary }}
                />
              </View>
              <Divider />

              <View style={styles.toggleRow}>
                <View style={styles.toggleInfo}>
                  <Text style={styles.toggleTitle}>Nutrition & Diet Care</Text>
                  <Text style={styles.toggleDesc}>Dietary plan requests, pending reviews, and meal log alerts.</Text>
                </View>
                <Switch
                  value={prefDraft.diet_reminders ?? true}
                  onValueChange={(v) => handleTogglePref('diet_reminders', v)}
                  trackColor={{ false: colors.border, true: colors.primary }}
                />
              </View>
            </Card>

            {/* Delivery Channels */}
            <Card style={styles.cardSection}>
              <View style={styles.cardHeader}>
                <Icon name="phone" size={20} color={colors.primary} />
                <Text style={styles.cardTitle}>Delivery Channels</Text>
              </View>
              <Text style={styles.cardSubtitle}>
                Select delivery methods. Plain lock-screen push previews never display diagnostic codes or private health details.
              </Text>
              <Divider />

              <View style={styles.toggleRow}>
                <View style={styles.toggleInfo}>
                  <Text style={styles.toggleTitle}>In-App Notification Centre</Text>
                  <Text style={styles.toggleDesc}>Real-time badge and notification drawer inside NaiviSense.</Text>
                </View>
                <Switch
                  value={prefDraft.in_app_enabled ?? true}
                  onValueChange={(v) => handleTogglePref('in_app_enabled', v)}
                  trackColor={{ false: colors.border, true: colors.primary }}
                />
              </View>
              <Divider />

              <View style={styles.toggleRow}>
                <View style={styles.toggleInfo}>
                  <Text style={styles.toggleTitle}>Device Push Notifications</Text>
                  <Text style={styles.toggleDesc}>Android device notifications with sanitized clinical privacy previews.</Text>
                </View>
                <Switch
                  value={prefDraft.push_enabled ?? true}
                  onValueChange={(v) => handleTogglePref('push_enabled', v)}
                  trackColor={{ false: colors.border, true: colors.primary }}
                />
              </View>
              <Divider />

              <View style={styles.toggleRow}>
                <View style={styles.toggleInfo}>
                  <Text style={styles.toggleTitle}>Email Summaries</Text>
                  <Text style={styles.toggleDesc}>Secure email notifications for high-priority clinical milestones.</Text>
                </View>
                <Switch
                  value={prefDraft.email_enabled ?? true}
                  onValueChange={(v) => handleTogglePref('email_enabled', v)}
                  trackColor={{ false: colors.border, true: colors.primary }}
                />
              </View>
            </Card>

            {/* Quiet Hours */}
            <Card style={styles.cardSection}>
              <View style={styles.cardHeader}>
                <Icon name="clock" size={20} color={colors.primary} />
                <Text style={styles.cardTitle}>Quiet Hours & Timezone</Text>
              </View>
              <Text style={styles.cardSubtitle}>
                Pause non-urgent reminders during quiet hours. Critical safety alerts bypass quiet hours.
              </Text>
              <Divider />

              <View style={styles.toggleRow}>
                <View style={styles.toggleInfo}>
                  <Text style={styles.toggleTitle}>Enable Quiet Hours</Text>
                  <Text style={styles.toggleDesc}>Held reminders will dispatch automatically when quiet hours end.</Text>
                </View>
                <Switch
                  value={prefDraft.quiet_hours_enabled ?? false}
                  onValueChange={(v) => handleTogglePref('quiet_hours_enabled', v)}
                  trackColor={{ false: colors.border, true: colors.primary }}
                />
              </View>

              {prefDraft.quiet_hours_enabled && (
                <View style={styles.quietHoursInputRow}>
                  <View style={styles.quietInputBox}>
                    <Text style={styles.inputLabel}>Starts At (HH:MM)</Text>
                    <TextInput
                      style={styles.timeInput}
                      value={prefDraft.quiet_hours_start || '22:00'}
                      onChangeText={(t) => setPrefDraft((p) => ({ ...p, quiet_hours_start: t }))}
                      placeholder="22:00"
                      maxLength={5}
                    />
                  </View>
                  <View style={styles.quietInputBox}>
                    <Text style={styles.inputLabel}>Ends At (HH:MM)</Text>
                    <TextInput
                      style={styles.timeInput}
                      value={prefDraft.quiet_hours_end || '07:00'}
                      onChangeText={(t) => setPrefDraft((p) => ({ ...p, quiet_hours_end: t }))}
                      placeholder="07:00"
                      maxLength={5}
                    />
                  </View>
                </View>
              )}

              <View style={styles.tzInfoBox}>
                <Icon name="mail" size={16} color={colors.textSecondary} />
                <Text style={styles.tzInfoText}>
                  Configured Timezone: {prefDraft.timezone || 'Asia/Kolkata'}
                </Text>
              </View>
            </Card>

            <View style={styles.saveActionBox}>
              <Button
                label={savingPrefs ? 'Saving Preferences...' : 'Save Notification Preferences'}
                onPress={handleSavePreferences}
                disabled={savingPrefs}
              />
            </View>
          </View>
        )}

        {/* ================= TAB 2: REMINDERS TIMELINE ================= */}
        {activeTab === 'reminders' && (
          <View style={styles.sectionWrap}>
            {/* Category Filter Chips */}
            <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={styles.filterChipScroll}>
              {['all', 'appointment', 'home_activity', 'documentation', 'clinical_review', 'diet'].map((cat) => (
                <Pressable
                  key={cat}
                  style={[styles.filterChip, reminderFilter === cat && styles.filterChipActive]}
                  onPress={() => setReminderFilter(cat)}
                >
                  <Text style={[styles.filterChipText, reminderFilter === cat && styles.filterChipTextActive]}>
                    {cat === 'all' ? 'All Categories' : cat.replace('_', ' ').toUpperCase()}
                  </Text>
                </Pressable>
              ))}
            </ScrollView>

            {filteredReminders.length === 0 ? (
              <Empty
                icon="bell"
                title="No Reminders in Queue"
                detail="All upcoming reminders have either been delivered, rescheduled, or cleared."
              />
            ) : (
              filteredReminders.map((rem) => {
                const iconName = CATEGORY_ICONS[rem.category] || 'bell';
                const isPendingOrScheduled = rem.status === 'scheduled' || rem.status === 'pending';

                return (
                  <Card key={rem.id} style={styles.reminderCard}>
                    <View style={styles.reminderHeader}>
                      <View style={styles.iconCircle}>
                        <Icon name={iconName} size={18} color={colors.primary} />
                      </View>
                      <View style={styles.reminderMeta}>
                        <Text style={styles.reminderTitle}>{rem.title}</Text>
                        <Text style={styles.reminderTime}>
                          Scheduled: {new Date(rem.scheduled_at).toLocaleString([], { dateStyle: 'medium', timeStyle: 'short' })}
                        </Text>
                      </View>
                      <StatusBadge
                        status={rem.status === 'delivered' ? 'completed' : rem.status === 'cancelled' ? 'cancelled' : 'scheduled'}
                        label={rem.status.toUpperCase()}
                      />
                    </View>

                    <Text style={styles.reminderBody}>{rem.body}</Text>

                    {rem.failure_reason && (
                      <View style={styles.failureBox}>
                        <Icon name="alert-triangle" size={14} color={colors.warning} />
                        <Text style={styles.failureText}>{rem.failure_reason}</Text>
                      </View>
                    )}

                    {isPendingOrScheduled && (
                      <View style={styles.reminderActionsRow}>
                        <Button
                          label="Reschedule"
                          variant="secondary"
                          size="small"
                          onPress={() => {
                            setRescheduleReminderTarget(rem);
                            setNewScheduleTime(new Date(Date.now() + 3600000).toISOString());
                          }}
                        />
                        <Button
                          label="Cancel"
                          variant="ghost"
                          size="small"
                          onPress={() => handleCancelReminder(rem)}
                        />
                      </View>
                    )}
                  </Card>
                );
              })
            )}
          </View>
        )}

        {/* ================= TAB 3: CLINICAL ESCALATIONS ================= */}
        {activeTab === 'escalations' && isStaff && (
          <View style={styles.sectionWrap}>
            <View style={styles.metricsRow}>
              <Card style={styles.metricCard}>
                <Text style={styles.metricValue}>{activeEscalationsCount}</Text>
                <Text style={styles.metricLabel}>Active SLA Breaches</Text>
              </Card>
              <Card style={styles.metricCard}>
                <Text style={styles.metricValue}>
                  {escalations.filter((e) => e.status === 'acknowledged').length}
                </Text>
                <Text style={styles.metricLabel}>Under Clinical Review</Text>
              </Card>
              <Card style={styles.metricCard}>
                <Text style={styles.metricValue}>
                  {escalations.filter((e) => e.status === 'resolved').length}
                </Text>
                <Text style={styles.metricLabel}>Resolved (Safeguarded)</Text>
              </Card>
            </View>

            {escalations.length === 0 ? (
              <Empty
                icon="shield"
                title="Zero Active Escalations"
                detail="All clinical concerns, session notes, and diet requests are compliant with center SLA targets."
              />
            ) : (
              escalations.map((esc) => {
                const isActive = esc.status === 'active';
                const isAck = esc.status === 'acknowledged';

                return (
                  <Card key={esc.id} style={styles.escalationCard}>
                    <View style={styles.escalationHeader}>
                      <View style={[styles.iconCircle, { backgroundColor: colors.warningPale }]}>
                        <Icon name="alert-triangle" size={18} color={colors.warning} />
                      </View>
                      <View style={styles.escalationMeta}>
                        <Text style={styles.escalationEntity}>
                          {esc.entity_type.replace('_', ' ').toUpperCase()} #{esc.entity_id.slice(-6)}
                        </Text>
                        <Text style={styles.escalationCreated}>
                          Escalated {new Date(esc.created_at).toLocaleString([], { dateStyle: 'medium', timeStyle: 'short' })}
                        </Text>
                      </View>
                      <StatusBadge
                        status={esc.status === 'resolved' ? 'completed' : esc.status === 'acknowledged' ? 'in_progress' : 'error'}
                        label={esc.status.toUpperCase()}
                      />
                    </View>

                    <Text style={styles.escalationReason}>{esc.reason}</Text>

                    {esc.resolution_notes && (
                      <View style={styles.resolutionBox}>
                        <Text style={styles.resolutionHeader}>Clinical Resolution Notes:</Text>
                        <Text style={styles.resolutionNotes}>{esc.resolution_notes}</Text>
                      </View>
                    )}

                    <View style={styles.escalationActionsRow}>
                      {isActive && (
                        <Button
                          label="Acknowledge SLA"
                          variant="secondary"
                          size="small"
                          onPress={() => {
                            setAcknowledgeTarget(esc);
                            setAckNotes('');
                          }}
                        />
                      )}
                      {(isActive || isAck) && (
                        <Button
                          label="Resolve Escalation"
                          variant="primary"
                          size="small"
                          onPress={() => {
                            setResolveTarget(esc);
                            setResolveNotes('');
                          }}
                        />
                      )}
                    </View>
                  </Card>
                );
              })
            )}
          </View>
        )}

        {/* ================= TAB 4: SLA POLICIES ================= */}
        {activeTab === 'policies' && isSupervisor && (
          <View style={styles.sectionWrap}>
            <Card style={styles.cardSection}>
              <View style={styles.cardHeader}>
                <Icon name="shield" size={20} color={colors.primary} />
                <Text style={styles.cardTitle}>Configurable Clinical SLA Targets</Text>
              </View>
              <Text style={styles.cardSubtitle}>
                Centre thresholds for clinical reviews, documentation owe, and multidisciplinary escalation.
              </Text>
              <Divider />

              {policies.map((pol) => (
                <View key={pol.id} style={styles.policyRow}>
                  <View style={styles.policyInfo}>
                    <Text style={styles.policyTitle}>{pol.policy_type.replace('_', ' ').toUpperCase()}</Text>
                    <Text style={styles.policyDetails}>
                      Target Role: <Tag>{pol.target_role}</Tag> → Escalate To: <Tag>{pol.escalate_to_role}</Tag>
                    </Text>
                    <Text style={styles.policyDetails}>
                      SLA Threshold: <Text style={styles.policyBold}>{pol.threshold_hours} Hours</Text>
                    </Text>
                  </View>
                  <Button
                    label="Edit SLA"
                    variant="secondary"
                    size="small"
                    onPress={() => {
                      setEditingPolicy(pol);
                      setPolicyThresholdInput(String(pol.threshold_hours));
                    }}
                  />
                </View>
              ))}
            </Card>
          </View>
        )}
      </ScrollView>

      {/* ================= MODAL: RESCHEDULE REMINDER ================= */}
      <BottomSheet
        visible={Boolean(rescheduleReminderTarget)}
        title="Reschedule Smart Reminder"
        onClose={() => setRescheduleReminderTarget(null)}
      >
        <View style={styles.modalContent}>
          <Text style={styles.modalSub}>
            Enter ISO timestamp for new scheduled dispatch:
          </Text>
          <TextInput
            style={styles.modalInput}
            value={newScheduleTime}
            onChangeText={setNewScheduleTime}
            placeholder="2026-11-14T10:00:00Z"
          />
          <View style={styles.modalActions}>
            <Button
              label="Save New Time"
              onPress={handleRescheduleSubmit}
            />
          </View>
        </View>
      </BottomSheet>

      {/* ================= MODAL: ACKNOWLEDGE ESCALATION ================= */}
      <BottomSheet
        visible={Boolean(acknowledgeTarget)}
        title="Acknowledge Clinical SLA Escalation"
        onClose={() => setAcknowledgeTarget(null)}
      >
        <View style={styles.modalContent}>
          <Text style={styles.modalSub}>
            Record supervisory acknowledgement for {acknowledgeTarget?.entity_type} #{acknowledgeTarget?.entity_id.slice(-6)}:
          </Text>
          <TextInput
            style={[styles.modalInput, styles.textArea]}
            value={ackNotes}
            onChangeText={setAckNotes}
            placeholder="e.g. Under active review with lead therapist. Contacting clinician."
            multiline
            numberOfLines={3}
          />
          <View style={styles.modalActions}>
            <Button
              label="Confirm Supervisory Review"
              onPress={handleAcknowledgeSubmit}
            />
          </View>
        </View>
      </BottomSheet>

      {/* ================= MODAL: RESOLVE ESCALATION ================= */}
      <BottomSheet
        visible={Boolean(resolveTarget)}
        title="Resolve Clinical Escalation"
        onClose={() => setResolveTarget(null)}
      >
        <View style={styles.modalContent}>
          <Text style={styles.modalSub}>
            Clinical resolution notes are mandatory to resolve an escalation:
          </Text>
          <TextInput
            style={[styles.modalInput, styles.textArea]}
            value={resolveNotes}
            onChangeText={setResolveNotes}
            placeholder="Detail the clinical intervention or documentation completed..."
            multiline
            numberOfLines={4}
          />
          <View style={styles.modalActions}>
            <Button
              label="Mark Escalation Resolved"
              disabled={!resolveNotes.trim()}
              onPress={handleResolveSubmit}
            />
          </View>
        </View>
      </BottomSheet>

      {/* ================= MODAL: EDIT SLA POLICY ================= */}
      <BottomSheet
        visible={Boolean(editingPolicy)}
        title={`Edit ${editingPolicy?.policy_type} SLA`}
        onClose={() => setEditingPolicy(null)}
      >
        <View style={styles.modalContent}>
          <Text style={styles.modalSub}>
            Specify SLA breach threshold in hours before supervisory notification:
          </Text>
          <TextInput
            style={styles.modalInput}
            value={policyThresholdInput}
            onChangeText={setPolicyThresholdInput}
            keyboardType="number-pad"
            placeholder="48"
          />
          <View style={styles.modalActions}>
            <Button
              label="Update SLA Policy"
              onPress={handlePolicySave}
            />
          </View>
        </View>
      </BottomSheet>
    </Screen>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    backgroundColor: colors.background,
  },
  loadingContainer: {
    flex: 1,
    justifyContent: 'center',
    alignItems: 'center',
  },
  bannerWrap: {
    marginHorizontal: space.md,
    marginTop: space.sm,
  },
  tabBar: {
    flexDirection: 'row',
    backgroundColor: colors.surface,
    borderBottomWidth: 1,
    borderBottomColor: colors.border,
    paddingHorizontal: space.md,
  },
  tabItem: {
    flexDirection: 'row',
    alignItems: 'center',
    paddingVertical: space.md,
    paddingHorizontal: space.sm,
    marginRight: space.md,
    gap: space.xs,
    borderBottomWidth: 2,
    borderBottomColor: 'transparent',
  },
  tabItemActive: {
    borderBottomColor: colors.primary,
  },
  tabLabel: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
    fontWeight: '500',
  },
  tabLabelActive: {
    color: colors.primary,
    fontWeight: '700',
  },
  scrollContent: {
    padding: space.md,
    paddingBottom: space.xxl,
  },
  wideContent: {
    maxWidth: 900,
    alignSelf: 'center',
    width: '100%',
  },
  sectionWrap: {
    gap: space.md,
  },
  cardSection: {
    padding: space.lg,
    borderRadius: radius.md,
    backgroundColor: colors.surface,
    borderWidth: 1,
    borderColor: colors.border,
    gap: space.sm,
  },
  cardHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  cardTitle: {
    ...typographyStyles.sectionTitle,
    color: colors.textPrimary,
  },
  cardSubtitle: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
  },
  toggleRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingVertical: space.sm,
  },
  toggleInfo: {
    flex: 1,
    paddingRight: space.md,
  },
  toggleTitle: {
    ...typographyStyles.body,
    fontWeight: '600',
    color: colors.textPrimary,
  },
  toggleDesc: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginTop: 2,
  },
  quietHoursInputRow: {
    flexDirection: 'row',
    gap: space.md,
    marginTop: space.sm,
  },
  quietInputBox: {
    flex: 1,
  },
  inputLabel: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginBottom: space.xs,
  },
  timeInput: {
    backgroundColor: colors.surfaceMuted,
    borderWidth: 1,
    borderColor: colors.border,
    borderRadius: radius.sm,
    padding: space.sm,
    color: colors.textPrimary,
    fontSize: 14,
  },
  tzInfoBox: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    marginTop: space.xs,
  },
  tzInfoText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  saveActionBox: {
    marginTop: space.sm,
  },
  filterChipScroll: {
    flexDirection: 'row',
    gap: space.xs,
    paddingBottom: space.xs,
  },
  filterChip: {
    paddingHorizontal: space.md,
    paddingVertical: space.xs,
    borderRadius: radius.full,
    backgroundColor: colors.surfaceMuted,
    borderWidth: 1,
    borderColor: colors.border,
  },
  filterChipActive: {
    backgroundColor: colors.primary,
    borderColor: colors.primary,
  },
  filterChipText: {
    ...typographyStyles.caption,
    fontWeight: '600',
    color: colors.textSecondary,
  },
  filterChipTextActive: {
    color: colors.surface,
  },
  reminderCard: {
    padding: space.md,
    backgroundColor: colors.surface,
    borderWidth: 1,
    borderColor: colors.border,
    borderRadius: radius.md,
    gap: space.xs,
  },
  reminderHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  iconCircle: {
    width: 36,
    height: 36,
    borderRadius: 18,
    backgroundColor: colors.surfaceMuted,
    justifyContent: 'center',
    alignItems: 'center',
  },
  reminderMeta: {
    flex: 1,
  },
  reminderTitle: {
    ...typographyStyles.body,
    fontWeight: '700',
    color: colors.textPrimary,
  },
  reminderTime: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  reminderBody: {
    ...typographyStyles.bodySecondary,
    color: colors.textPrimary,
    marginTop: space.xs,
  },
  failureBox: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    backgroundColor: colors.warningPale,
    padding: space.xs,
    borderRadius: radius.xs,
    marginTop: space.xs,
  },
  failureText: {
    ...typographyStyles.caption,
    color: colors.warning,
  },
  reminderActionsRow: {
    flexDirection: 'row',
    gap: space.sm,
    marginTop: space.sm,
    justifyContent: 'flex-end',
  },
  metricsRow: {
    flexDirection: 'row',
    gap: space.sm,
  },
  metricCard: {
    flex: 1,
    padding: space.md,
    alignItems: 'center',
    backgroundColor: colors.surface,
    borderWidth: 1,
    borderColor: colors.border,
    borderRadius: radius.md,
  },
  metricValue: {
    ...typographyStyles.pageTitle,
    color: colors.primary,
  },
  metricLabel: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    textAlign: 'center',
    marginTop: space.xxs,
  },
  escalationCard: {
    padding: space.md,
    backgroundColor: colors.surface,
    borderWidth: 1,
    borderColor: colors.border,
    borderRadius: radius.md,
    gap: space.xs,
  },
  escalationHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  escalationMeta: {
    flex: 1,
  },
  escalationEntity: {
    ...typographyStyles.body,
    fontWeight: '700',
    color: colors.textPrimary,
  },
  escalationCreated: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  escalationReason: {
    ...typographyStyles.bodySecondary,
    color: colors.error,
    fontWeight: '600',
    marginTop: space.xs,
  },
  resolutionBox: {
    backgroundColor: colors.surfaceMuted,
    padding: space.sm,
    borderRadius: radius.sm,
    marginTop: space.xs,
  },
  resolutionHeader: {
    ...typographyStyles.caption,
    fontWeight: '700',
    color: colors.textPrimary,
  },
  resolutionNotes: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginTop: 2,
  },
  escalationActionsRow: {
    flexDirection: 'row',
    gap: space.sm,
    marginTop: space.sm,
    justifyContent: 'flex-end',
  },
  policyRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingVertical: space.sm,
    borderBottomWidth: 1,
    borderBottomColor: colors.border,
  },
  policyInfo: {
    flex: 1,
    paddingRight: space.md,
    gap: 2,
  },
  policyTitle: {
    ...typographyStyles.body,
    fontWeight: '700',
    color: colors.textPrimary,
  },
  policyDetails: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  policyBold: {
    fontWeight: '700',
    color: colors.textPrimary,
  },
  modalContent: {
    gap: space.sm,
  },
  modalSub: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
  },
  modalInput: {
    backgroundColor: colors.surfaceMuted,
    borderWidth: 1,
    borderColor: colors.border,
    borderRadius: radius.sm,
    padding: space.md,
    color: colors.textPrimary,
    fontSize: 14,
  },
  textArea: {
    height: 90,
    textAlignVertical: 'top',
  },
  modalActions: {
    marginTop: space.md,
  },
});
