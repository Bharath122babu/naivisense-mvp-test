/** Metrics from authorised server records. Never infer treatment effectiveness from counts. */
export interface ChildReportSummary { totalSessions:number; completedSessions:number; upcomingSessions:number; alertCount:number; assessmentCount:number }
export function summarizeChildRecords(sessions: unknown, alerts: unknown, assessments: unknown): ChildReportSummary {
  if (!Array.isArray(sessions) || !Array.isArray(alerts) || !Array.isArray(assessments)) {
    throw Error('The server returned malformed clinical-report lists.');
  }
  for (const item of [...sessions,...alerts,...assessments]) {
    if (!item || typeof item !== 'object' || Array.isArray(item)) throw Error('Malformed clinical-report record.');
  }
  const states = sessions as Array<Record<string,unknown>>;
  return {totalSessions:states.length,
    completedSessions:states.filter(item=>item.status==='completed').length,
    upcomingSessions:states.filter(item=>item.status==='scheduled' || item.status==='confirmed').length,
    alertCount:alerts.length, assessmentCount:assessments.length};
}
