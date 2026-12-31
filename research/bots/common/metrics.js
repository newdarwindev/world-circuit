'use strict';

function wilson(successes, trials, z=1.96) {
  if (!Number.isInteger(successes)||!Number.isInteger(trials)||trials<0||successes<0||successes>trials)
    throw new RangeError('Wilson input must satisfy 0 <= successes <= trials');
  if (!trials) return null;
  const p=successes/trials,z2=z*z,den=1+z2/trials,center=(p+z2/(2*trials))/den;
  const half=z*Math.sqrt(p*(1-p)/trials+z2/(4*trials*trials))/den;
  return [Math.max(0,center-half),Math.min(1,center+half)];
}
module.exports={wilson};
