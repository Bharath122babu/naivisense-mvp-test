/** Client-side cache scope. This is display isolation, not a substitute for server RBAC. */
export function remoteIdentityScope(status:string,userId?:string|null,centreId?:string|null,role?:string|null):string {
  if(status!=='authenticated'||!userId)return `closed:${status}`;
  return JSON.stringify(['identity',userId,centreId??null,role??null]);
}
