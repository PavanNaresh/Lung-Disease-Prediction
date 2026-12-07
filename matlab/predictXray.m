%predictXray.m
% PREDICTXRAY: Enhance image and predict lung disease class
% Usage:
%   result = predictXray("test.png")
%   result = predictXray("test.png", "xrayNet.mat")

function result = predictXray(imagePath, modelFile)

if nargin < 2
    modelFile = "xrayNet.mat";
end

S = load(modelFile);
net = S.net;
classNames = S.classNames;
inSize = S.inSize;

%% Enhance image and predict
raw = imread(imagePath);
img = enhanceXray(raw, inSize);

scores = predict(net, single(img));
scores = double(scores(:))';

% Store scores using the model's exact class names
classScores = struct();

for k = 1:numel(classNames)
    key = matlab.lang.makeValidName(char(classNames{k}));
    classScores.(key) = scores(k);
end

% Get the highest-scoring class
[conf, idx] = max(scores);
disease = string(classNames{idx});

% Initialize result
result = struct( ...
    "disease", disease, ...
    "confidence", conf, ...
    "classScores", classScores, ...
    "enhancedImage", img);

%% Normal class: no disease localization
if strcmpi(strtrim(char(disease)), "NORMAL")
    result.region = "Not assessed";
    result.areaPercent = NaN;
    result.boundingBox = [];
    result.heatmap = [];
    result.overlay = [];
    return
end

%% Grad-CAM for the predicted class
cam = gradCAM(net, img, idx);
cam = imresize(cam, [size(img, 1), size(img, 2)]);
cam = mat2gray(cam);

%% Approximate lung mask
g = imgaussfilt(img(:, :, 1), 4);

lung = imbinarize(g, graythresh(g)) == 0;
lung = imclearborder(lung);
lung = bwareaopen(lung, 500);
lung = imfill(lung, "holes");
lung = bwareafilt(lung, 2);

% Fallback if segmentation fails
if nnz(lung) < 0.05 * numel(lung)
    lung = true(size(lung));
end

%% Experimental Grad-CAM area estimate
hot = (cam > 0.5) & lung;
hot = bwareaopen(hot, 30);

areaPct = 100 * nnz(hot) / max(nnz(lung), 1);

props = regionprops(hot, "BoundingBox", "Centroid");

if ~isempty(props)
    [~, big] = max(arrayfun( ...
        @(p) p.BoundingBox(3) * p.BoundingBox(4), props));

    bbox = props(big).BoundingBox;

    % Use the largest region for the displayed location estimate
    c = props(big).Centroid;

    % Image-side estimate only; not a validated anatomical localization
    if c(1) < size(img, 2) / 2
        side = "Right";
    else
        side = "Left";
    end

    third = ceil(3 * c(2) / size(img, 1));
    zone = ["upper", "middle", "lower"];

    region = side + " " + ...
        zone(min(max(third, 1), 3)) + " zone";
else
    bbox = [];
    region = "Not localized";
end

%% Overlay (experimental visualization)
overlay = labeloverlay(img, hot, ...
    Colormap=[1 0 0], Transparency=0.6);

result.areaPercent = areaPct;
result.region = region;
result.boundingBox = bbox;
result.heatmap = cam;
result.overlay = overlay;

end
