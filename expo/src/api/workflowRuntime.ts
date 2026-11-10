import { api } from './session';
import { createWorkflows } from './workflows';
export const workflows = createWorkflows(api);
