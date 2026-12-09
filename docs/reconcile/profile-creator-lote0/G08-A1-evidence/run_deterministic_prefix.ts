import fs from 'node:fs';
import path from 'node:path';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {performance} from 'node:perf_hooks';
type Payload=Record<string,any>;type Execution=any;type Config=any;type Fetcher=any;
const SHA40_RE=/^[0-9a-f]{40}$/;
// Fixture adapters only. Never contact a server or grant a real authority.
let calls:any[]=[];
async function creatorReadRows(config:any,fetchFn:any,id:string,select:string,stepIds:string[]){calls.push({source:'fixture_ledger',stepIds});return fetchFn.rows.filter((r:any)=>stepIds.includes(r.step_id));}
async function githubGet(fetchFn:any,p:string){calls.push({source:'fixture_github',path:p});return fetchFn.github[p]??{ok:false,data:null};}
