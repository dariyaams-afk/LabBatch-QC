// Browser glue only. decodeFile and evaluate are compiled MoonBit exports.
self.onmessage = ({data: {source, settings, levels}}) => {
  try {
    const input = typeof source === 'string' ? {text:source} : JSON.parse(decodeFile(new Uint8Array(source)));
    if (input.error) {
      self.postMessage({error:input.error, badFile:true});
      return;
    }
    const {limit, minimum, curve, xu, yu, note, model} = settings;
    if (levels) {
      const validation = validateLevels(input.text, model, curve);
      const reply = JSON.parse(validation);
      self.postMessage(reply.error ? reply : {validation});
      return;
    }
    const result = JSON.parse(evaluate(input.text, limit, minimum, curve, xu, yu, note, model));
    self.postMessage({source:input.text, ...result});
  } catch (error) {
    self.postMessage({error:String(error)});
  }
};
