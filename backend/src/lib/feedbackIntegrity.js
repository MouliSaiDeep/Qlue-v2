'use strict';

// These checks cover explicit attribution and personal claims. They do not
// establish semantic agreement between arbitrary prose and an answer.
function normalize(value) {
 return String(value).normalize('NFKC').trim().toLowerCase().replace(/[’‘]/g,"'").replace(/[‐‑–—]/g,'-').replace(/[.!?]+$/,'')
  .replace(/(\d),(?=\d{3}\b)/g,'$1').replace(/\bpercent\b/g,'%')
  .match(/[\p{L}\p{N}_]+(?:['.][\p{L}\p{N}_]+)*|[<>=!+*/%&|^~#-]+/gu)?.join(' ')||'';
}
const quotation=/"([^"\n]+)"|“([^”\n]+)”|(?<![\p{L}\p{N}])'((?:[^'\n]|(?<=[\p{L}\p{N}])'(?=[\p{L}\p{N}]))+)'|‘((?:[^’\n]|(?<=[\p{L}\p{N}])’(?=[\p{L}\p{N}]))+)’|`([^`\n]+)`/gu;
const attribution=/\b(?:(?:you|the candidate) (?:said|stated|wrote|mentioned|explained|reported|claimed|noted|answered)|your (?:answer|response) (?:says|states|reads))\s*(?:in (?:your|the) (?:answer|response)\s*)?(?:that\s*)?[:,]?\s*$/i;
function inventedQuote(value,evidence) {
 for(const match of value.matchAll(quotation)) {
  if(!attribution.test(value.slice(0,match.index)))continue;
  if(match[5]!==undefined){
   // Code literals retain case, operators and whitespace inside string values.
   if(!evidence.includes(match[5].trim()))return true;
  }else if(!(' '+normalize(evidence)+' ').includes(' '+normalize(match.slice(1).find(v=>v!==undefined))+' '))return true;
 }
 return false;
}
const personalTrait=/\byou (?:are|seem|appear|sound)\s+(?:(?:very|highly|exceptionally|naturally)\s+)?(?:confident|anxious|charismatic|employable|a natural leader)\b|\b(?:you (?:show|demonstrate|have)|your (?:answer|response) (?:shows|demonstrates))\s+(?:(?:strong|exceptional|great|natural|leadership)\s+)*(?:confidence(?!\s+interval)|charisma|leadership potential|employability)\b|\byour (?:personality|employability|leadership potential)\b/i;
const claims=/\b(?:you (?:have|hold|earned|obtained|received|completed)\s+(?:(?:an?|the|your)\s+)?(?:ph\.?d\.?|doctorate|doctoral degree|master'?s(?: degree)?|bachelor'?s(?: degree)?|degree(?!\s+of\b)|certification)|your (?:ph\.?d\.?|doctorate|degree(?!\s+of\b)|certification)|you (?:work|worked|interned|were employed|are employed) (?:at|for)|you (?:are|were|work as|worked as|served as)\s+(?:an?\s+)?(?:(?:senior|junior|staff|principal|lead|software|backend|frontend)\s+)*(?:engineer|developer|manager|director|researcher|professor|analyst)|you (?:have )?(?:won|ranked|received an? award|earned an? award))\b[^.!?\n]*/gi;
const ignored=new Set('you your i my a an the at for from as in of and have has had hold earned obtained received completed work worked interned were are was employed served won ranked report reported state stated'.split(' '));
function claimWords(value) {
 return normalize(value.replace(/\bph\.?d\.?\b|\bdoctoral degree\b/gi,'doctorate')).split(' ').filter(w=>!ignored.has(w));
}
const metricClaim=/\b(?:you (?:have )?|your(?:\s+[\p{L}]+){0,4}\s+)(?:reduced|increased|improved|grew|saved|generated|delivered|achieved|led|managed|earned|added|built|implemented|set)\b(?:[^.!?\n]|(?<=\d)\.(?=\d))*\d(?:[^.!?\n]|(?<=\d)\.(?=\d))*/giu;
const numbers=value=>normalize(value).match(/\b\d+(?:\.\d+)?(?:\s*%)?/g)||[];
function unsafe(value,evidence) {
 if(!/\b(?:you|your|the candidate)\b/i.test(value))return false;
 if(inventedQuote(value,evidence))return true;
 const prose=value.replace(quotation,' ');
 if(personalTrait.test(prose))return true;
 for(const match of prose.matchAll(claims)){
  const reference=new Set(claimWords(evidence));
  if(claimWords(match[0]).some(word=>!reference.has(word)))return true;
 }
 for(const match of prose.matchAll(metricClaim)){
  const supportedNumbers=new Set(numbers(evidence));
  if(numbers(match[0]).some(n=>!supportedNumbers.has(n)))return true;
 }
 return false;
}
function genericAdvice(value) {
 return /^(?:(?:give|add|provide) (?:some |more )?details(?: to make (?:the|your) answer stronger)?|be more specific|improve (?:the|your) answer|keep practi[sc]ing|try harder)[.!\s]*$/i.test(value.trim());
}
module.exports={unsafe,genericAdvice};
